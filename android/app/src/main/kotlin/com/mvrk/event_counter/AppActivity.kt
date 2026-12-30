package com.mvrk.event_counter

import android.app.ActivityManager
import android.appwidget.AppWidgetManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import android.view.WindowManager
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import es.antonborri.home_widget.HomeWidgetPlugin
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONException
import java.io.File
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import kotlin.concurrent.thread

/**
 * The only screen of the app. The entries for home screens, one for each icon, are aliases of it; see
 * [AppIcons]. Everything else must open this class, as any of them can be off.
 */
class AppActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null

    /** The care task whose notification was tapped, until the app asks for it. */
    private var openedCareTask: String? = null

    /** The same for the event whose widget or live notification was tapped. */
    private var openedEvent: String? = null

    /** The page that the tap on a widget opens, see [WidgetPlace.openPage]. */
    private var openedPage: String? = null

    /** What was typed for a new event, if the form is to be opened with it. */
    private var newEvent: String? = null
    private val tellInboxChanged: () -> Unit = {
        runOnUiThread { channel?.invokeMethod("careInboxChanged", null) }
    }
    private val tellLiveChanged: () -> Unit = {
        runOnUiThread { channel?.invokeMethod("liveChanged", null) }
    }

    private val tellWidgetChanged: () -> Unit = {
        runOnUiThread { channel?.invokeMethod("widgetChanged", null) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        thread { AppIcons.repair(applicationContext) }
        // Not again when Android brings back the activity, or it is opened from the recent apps.
        if (savedInstanceState == null &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
        ) {
            openTapped(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openTapped(intent)
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations && isLeft()) thread { AppIcons.change(applicationContext) }
    }

    /** Whether the user went away, and not only to a screen the app has opened, such as a file picker. */
    private fun isLeft(): Boolean = try {
        val top = getSystemService(ActivityManager::class.java).appTasks
            .mapNotNull { it.taskInfo }
            .firstOrNull { it.baseActivity?.packageName == packageName }?.topActivity
        top == null || top.packageName == packageName
    } catch (_: RuntimeException) {
        // The task was removed just now.
        true
    }

    /** The normal one reads that of the alias the app was opened with, which can be off by now. */
    override fun getMetaData(): Bundle? = packageManager
        .getActivityInfo(ComponentName(this, AppActivity::class.java), PackageManager.GET_META_DATA)
        .metaData

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel = null
        // A new activity may have taken over already.
        if (CareReceiver.onInboxChanged === tellInboxChanged) CareReceiver.onInboxChanged = null
        if (LiveReceiver.onChanged === tellLiveChanged) LiveReceiver.onChanged = null
        if (WidgetReceiver.onChanged === tellWidgetChanged) WidgetReceiver.onChanged = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "event_counter/app"
        )
        this.channel = channel
        CareReceiver.onInboxChanged = tellInboxChanged
        LiveReceiver.onChanged = tellLiveChanged
        WidgetReceiver.onChanged = tellWidgetChanged
        CareReceiver.refreshLater(applicationContext)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setAppIcon" -> {
                    AppIcons.choose(this, call.arguments as String)
                    result.success(null)
                }
                "keepAppIcon" -> result.success(AppIcons.keepCurrent(this))
                "saveWidgetData" -> {
                    saveWidgetData(call.arguments())
                    result.success(null)
                }
                "pinWidget" -> result.success(requestPinWidget(this, call.arguments as String?))
                "canPinWidgets" -> result.success(canPinWidgets(this))
                "placedWidgets" -> answerLater(call, result) { MoreWidgets.placed(this) }
                "scheduledMinuteOfDay" -> result.success(scheduledMinuteOfDay(call.arguments as Int))
                "canAskForNotifications" ->
                    result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
                "rearmNotifications" ->
                    EventReminders.refresh(applicationContext) { result.success(null) }
                "timeZone" -> result.success(ZoneId.systemDefault().id)
                "keepScreenOn" -> {
                    keepScreenOn(call.arguments as Boolean)
                    result.success(null)
                }
                "moveToBackground" -> result.success(moveTaskToBack(true))
                "installUpdate" -> result.success(installUpdate(File(call.arguments as String)))
                "hidePreview" -> {
                    hidePreview(call.arguments as Boolean)
                    result.success(null)
                }
                "readCareInbox" -> answerLater(call, result) {
                    CareReceiver.files(this).readInbox().map { it.toJson().toString() }
                }
                "confirmCareInbox" -> answerLater(call, result) {
                    CareReceiver.confirm(applicationContext, call.arguments()!!)
                }
                "setCarePlan" -> answerLater(call, result) {
                    CareReceiver.setPlan(applicationContext, call.arguments as String)
                }
                "readLiveInbox" -> answerLater(call, result) {
                    LiveReceiver.files(this).readInbox().map { it.toJson().toString() }
                }
                "confirmLiveInbox" -> answerLater(call, result) {
                    LiveReceiver.files(this).confirm(call.arguments()!!)
                }
                "setLiveCards" -> answerLater(call, result) {
                    LiveReceiver.setCards(applicationContext, call.arguments as String)
                }
                "startLive" -> answerLater(call, result) {
                    LiveReceiver.start(applicationContext, call.arguments as String)
                }
                "endLive" -> answerLater(call, result) {
                    LiveReceiver.end(applicationContext, call.arguments as String)
                }
                "isLivePromotionOff" -> result.success(LiveNotifications.isPromotionOff(this))
                "openLivePromotionSettings" ->
                    result.success(LiveNotifications.openPromotionSettings(this))
                "readWidgetInbox" -> answerLater(call, result) {
                    WidgetReceiver.files(this).readInbox().map { it.toString() }
                }
                "confirmWidgetInbox" -> answerLater(call, result) {
                    WidgetReceiver.confirm(applicationContext, call.arguments()!!)
                }
                "setWidgetPlan" -> answerLater(call, result) {
                    WidgetReceiver.setPlan(applicationContext, call.arguments as String)
                }
                "canSetExactAlarms" -> result.success(CareReceiver.canBeExact(this))
                "openExactAlarmSettings" -> result.success(openExactAlarmSettings())
                "takeOpenedCareTask" -> {
                    result.success(openedCareTask)
                    openedCareTask = null
                }
                "takeOpenedEvent" -> {
                    result.success(openedEvent)
                    openedEvent = null
                }
                "takeOpenedPage" -> {
                    result.success(openedPage)
                    openedPage = null
                }
                "takeNewEvent" -> {
                    result.success(newEvent)
                    newEvent = null
                }
                "readSpendlight" -> thread {
                    val answer = SpendlightLink.read(applicationContext)
                    runOnUiThread { result.success(answer) }
                }
                "askSpendlight" -> askSpendlight(call.arguments()!!, result)
                "skipDaily" -> {
                    EventReminders.skip(
                        this, call.argument<Int>("id")!!, LocalDate.parse(call.argument<String>("day")!!)
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Only the latest tap counts, if the app has not asked for the one before it. */
    private fun openTapped(intent: Intent) {
        val task = intent.getStringExtra(CareNotifications.EXTRA_TASK)
        val event = intent.getStringExtra(EventCounterWidgetProvider.EXTRA_EVENT)
        val typed = intent.getStringExtra(EXTRA_NEW_EVENT)
        val page = intent.getStringExtra(WidgetPlace.EXTRA_PAGE)
        if (task == null && event == null && typed == null && page == null) return
        openedCareTask = task
        openedEvent = event
        newEvent = typed
        openedPage = page
        // While the app starts, nobody listens yet. It asks for them when it is ready.
        channel?.invokeMethod(if (task != null) "careTaskOpened" else "eventOpened", null)
    }

    companion object {
        const val EXTRA_NEW_EVENT = "new_event"
    }

    /**
     * Hands over what to open, and opens Spendlight. Without a wish it only opens. In a thread of its
     * own: Spendlight may have to start first, and reminders should not wait for that.
     */
    private fun askSpendlight(wish: Map<String, String?>, result: MethodChannel.Result) {
        thread {
            val isTaken = wish.isEmpty() || SpendlightLink.ask(this, wish)
            val intent = if (isTaken) SpendlightLink.intent(this) else null
            runOnUiThread {
                val isOpen = intent != null && try {
                    startActivity(intent)
                    true
                } catch (_: ActivityNotFoundException) {
                    false
                }
                result.success(isOpen)
            }
        }
    }

    /** Runs [action] in the background, as it reads or writes files. */
    private fun answerLater(call: MethodCall, result: MethodChannel.Result, action: () -> Any?) =
        CareReceiver.work.execute {
            try {
                val answer = action().takeIf { it != Unit }
                runOnUiThread { result.success(answer) }
            } catch (e: Exception) {
                // Not only files: Android can refuse an alarm or a notification. The app asks again.
                Log.w("EventCounter", "${call.method} failed", e)
                runOnUiThread { result.error("care", e.message, null) }
            }
        }

    /** Opens Android's page for exact alarms. Returns false if there is none, as before Android 12. */
    private fun openExactAlarmSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return false
        return try {
            startActivity(
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName"))
            )
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    /**
     * Whether the list of recent apps may show what is on the screen. Before Android 13 this is only
     * possible together with blocking screenshots.
     */
    private fun hidePreview(hide: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!hide)
        } else if (hide) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    /**
     * Opens Android's screen for installing a downloaded version of this app. Android itself refuses
     * one with another signature. Returns a value of InstallStart in update_service.dart.
     */
    private fun installUpdate(file: File): String {
        val update = packageManager.getPackageArchiveInfo(file.path, 0)
        val installed = packageManager.getPackageInfo(packageName, 0)
        if (update?.packageName != packageName ||
            PackageInfoCompat.getLongVersionCode(update) <= PackageInfoCompat.getLongVersionCode(installed)
        ) {
            return "refused"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
            )
            return "needsPermission"
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        )
        return "started"
    }

    /** Stores everything the widgets show in one go. A value that is null is removed. */
    private fun saveWidgetData(values: Map<String, Any?>?) {
        val editor = HomeWidgetPlugin.getData(this).edit()
        values?.forEach { (key, value) ->
            when (value) {
                null -> editor.remove(key)
                is Boolean -> editor.putBoolean(key, value)
                is Int -> editor.putInt(key, value)
                is Long -> editor.putLong(key, value)
                else -> editor.putString(key, value as String)
            }
        }
        editor.apply()
    }

    /** While an update is downloaded: with the screen off, Android soon stops the app. */
    private fun keepScreenOn(on: Boolean) =
        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

    /** The local time of day of a daily notification, from flutter_local_notifications' storage. */
    private fun scheduledMinuteOfDay(id: Int): Int? = try {
        val stored = getSharedPreferences(EventReminders.LIST, MODE_PRIVATE)
            .getString(EventReminders.LIST, null)
        val all = JSONArray(stored ?: "[]")
        (0 until all.length()).map(all::getJSONObject).firstOrNull { it.optInt("id") == id }?.let {
            val time = if (it.has("scheduledDateTime")) {
                LocalDateTime.parse(it.getString("scheduledDateTime"))
                    .atZone(ZoneId.of(it.getString("timeZoneName")))
            } else {
                // Version 1.0.1 repeated from the moment the reminder was set.
                Instant.ofEpochMilli(it.getLong("calledAt")).atZone(ZoneId.systemDefault())
            }
            val local = time.withZoneSameInstant(ZoneId.systemDefault())
            local.hour * 60 + local.minute
        }
    } catch (_: JSONException) {
        null
    } catch (_: DateTimeException) {
        null
    }

    /** Whether the home screen can be asked to add a widget. Some cannot, and none before Android 8. */
    private fun canPinWidgets(context: Context) = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
        context.getSystemService(AppWidgetManager::class.java).isRequestPinAppWidgetSupported

    /** [kind] is one of [WidgetKind], "habits" or "new". Without it, it is that for an event. */
    private fun requestPinWidget(context: Context, kind: String?): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !canPinWidgets(context)) {
            return false
        }
        val provider = when (kind) {
            "habits" -> HabitWidgetProvider::class.java
            "new" -> NewEventWidgetProvider::class.java
            else -> WidgetKind.of(kind)?.provider ?: EventCounterLargeWidgetProvider::class.java
        }
        return context.getSystemService(AppWidgetManager::class.java)
            .requestPinAppWidget(ComponentName(context, provider), null, null)
    }
}

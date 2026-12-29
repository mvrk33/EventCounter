package com.mvrk.event_counter

import android.app.Activity
import android.app.DatePickerDialog
import android.content.Intent
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.SystemClock
import android.text.Editable
import android.text.TextWatcher
import android.text.format.DateFormat
import android.util.Log
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.EditText
import android.widget.ImageView
import android.widget.TextView
import android.widget.Toast
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import kotlin.math.min

/**
 * A small sheet over the home screen for a new event in one line. It is native, so that one can type at
 * once. What the line means is worked out by the app's own rules in Dart, in quick_event_main.dart, which
 * start behind it without a screen and without opening anything that is stored. The event goes into the
 * inbox of the widgets. Nothing of the app is shown here, so it also works while the app is locked.
 */
class QuickEventActivity : Activity() {
    private lateinit var line: EditText
    private lateinit var card: View
    private lateinit var save: Button

    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null

    /** The day the user picked, instead of the one in the line. */
    private var chosen: LocalDate? = null

    /** What the rules made of the line, and the question it answers. Null while they work. */
    private var answer: Map<String, Any?>? = null
    private var answered: Int = -1
    private var asked = 0
    private var wantsToSave = false

    /** The rules did not start or do not answer. Only the form of the app can help then. */
    private var isBroken = false
    private val giveUp = Runnable { if (answered != asked || channel == null) fail("No answer") }
    private var isSaving = false
    private val started = SystemClock.elapsedRealtime()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        chosen = WidgetPlan.dayOf(savedInstanceState?.getString(DATE))
        setContentView(R.layout.quick_event)
        line = findViewById(R.id.quick_line)
        card = findViewById(R.id.quick_card)
        save = findViewById(R.id.quick_save)
        style()
        makeRoom()

        findViewById<View>(R.id.quick_outside).setOnClickListener {
            // A tap beside the sheet must not lose what was typed.
            if (line.text.isBlank()) finish()
        }
        findViewById<View>(R.id.quick_date).setOnClickListener { pickDate() }
        save.setOnClickListener { save() }
        line.setOnEditorActionListener { _, action, _ ->
            (action == EditorInfo.IME_ACTION_DONE).also { if (it) save() }
        }
        line.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) = Unit
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) = Unit
            override fun afterTextChanged(s: Editable?) = read()
        })
        line.requestFocus()
        // After the sheet is on the screen, as starting Dart takes a moment.
        line.post { line.post(::startRules) }
        line.postDelayed(giveUp, START_TIME)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString(DATE, chosen?.toString())
    }

    override fun onDestroy() {
        channel = null
        line.removeCallbacks(giveUp)
        engine?.destroy()
        engine = null
        super.onDestroy()
    }

    private fun startRules() {
        if (isDestroyed) return
        Log.i(TAG, "New event: ready to type after ${SystemClock.elapsedRealtime() - started} ms")
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationComplete(applicationContext, null)
            // Without the plugins, which it does not need.
            val engine = FlutterEngine(applicationContext, null, false).also { this.engine = it }
            val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "event_counter/quick")
            channel.setMethodCallHandler { call, result ->
                if (call.method == "ready") {
                    Log.i(TAG, "New event: rules after ${SystemClock.elapsedRealtime() - started} ms")
                    this.channel = channel
                    result.success(null)
                    read()
                } else result.notImplemented()
            }
            engine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "package:event_counter/features/widgets/quick_event_main.dart", "quickEventMain"
                )
            )
        } catch (e: Throwable) {
            fail("$e")
        }
    }

    /** Says so, and offers the form of the app. What was typed goes there. */
    private fun fail(reason: String) {
        if (isBroken || isDestroyed) return
        Log.w(TAG, "The rules for a new event do not work: $reason")
        isBroken = true
        findViewById<TextView>(R.id.quick_title).setText(R.string.new_event)
        findViewById<TextView>(R.id.quick_when).setText(R.string.quick_broken)
        findViewById<ImageView>(R.id.quick_picture).setImageDrawable(null)
        findViewById<View>(R.id.quick_date).visibility = View.GONE
        paintCard(colours.accent)
        save.setText(R.string.quick_open_form)
    }

    private fun openForm() {
        startActivity(
            Intent(this, AppActivity::class.java)
                .setAction("com.mvrk.event_counter.NEW_EVENT")
                .putExtra(AppActivity.EXTRA_NEW_EVENT, line.text.toString().trim())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        )
        finish()
    }

    /** Asks what the line means. An answer to an earlier one is ignored. */
    private fun read() {
        if (isBroken) return
        val question = ++asked
        if (channel != null) {
            line.removeCallbacks(giveUp)
            line.postDelayed(giveUp, ANSWER_TIME)
        }
        val order = DateFormat.getDateFormatOrder(this)
        val plan = colours
        channel?.invokeMethod(
            "read", mapOf(
                "line" to line.text.toString(),
                "date" to chosen?.toString(),
                "dayFirst" to (order.indexOf('d') < order.indexOf('M')),
                "hue" to plan.hue,
                "strength" to plan.strength,
            ), object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (question != asked || isDestroyed || isBroken) return
                    line.removeCallbacks(giveUp)
                    @Suppress("UNCHECKED_CAST")
                    answer = result as Map<String, Any?>?
                    answered = question
                    show()
                    if (wantsToSave) save()
                }

                override fun error(code: String, message: String?, details: Any?) = fail("$message")

                override fun notImplemented() = fail("Not known")
            }
        )
    }

    private val colours: WidgetPlan by lazy {
        try {
            WidgetReceiver.files(this).readPlan()
        } catch (e: java.io.IOException) {
            WidgetPlan(isKnown = false)
        }
    }

    private fun show() {
        val read = answer
        val title = findViewById<TextView>(R.id.quick_title)
        val whenIt = findViewById<TextView>(R.id.quick_when)
        val picture = findViewById<ImageView>(R.id.quick_picture)
        val hasDate = read?.get("hasDate") == true
        findViewById<Button>(R.id.quick_date).setText(
            if (hasDate || chosen != null) R.string.quick_other_date else R.string.quick_date
        )
        if (read == null) {
            title.setText(R.string.new_event)
            whenIt.text = chosen?.let { dateText(it) } ?: getString(R.string.quick_hint)
            picture.setImageDrawable(null)
            paintCard(colours.accent)
            return
        }
        title.text = read["title"] as String
        whenIt.text = when {
            !hasDate -> getString(R.string.quick_no_date)
            read["repeats"] != null -> getString(R.string.quick_yearly, read["when"], read["repeats"])
            else -> read["when"] as String
        }
        val size = (76 * resources.displayMetrics.density).toInt()
        picture.setImageBitmap(FluentPictures.named(this, read["picture"] as String, size))
        paintCard((read["color"] as Number).toInt())
    }

    private fun dateText(day: LocalDate) = DateFormat.getLongDateFormat(this).format(
        java.util.Date.from(day.atStartOfDay(java.time.ZoneId.systemDefault()).toInstant())
    )

    private fun pickDate() {
        val day = chosen
            ?: (answer?.takeIf { it["hasDate"] == true }?.get("day") as String?)?.let(WidgetPlan::dayOf)
            ?: LocalDate.now()
        DatePickerDialog(this, { _, year, month, date ->
            chosen = LocalDate.of(year, month + 1, date)
            read()
            if (channel == null) show()
        }, day.year, day.monthValue - 1, day.dayOfMonth).show()
    }

    private fun save() {
        if (isSaving) return
        if (isBroken) return openForm()
        if (line.text.isBlank()) {
            line.error = getString(R.string.quick_no_name)
            return
        }
        // Typed faster than the rules have started: it is saved as soon as they have read it.
        wantsToSave = answered != asked
        if (wantsToSave) return
        val read = answer
        if (read == null) {
            line.error = getString(R.string.quick_no_name)
            return
        }
        // Never on a day the user has not seen.
        if (read["hasDate"] != true) return pickDate()

        isSaving = true
        val event = JSONObject(read["event"] as Map<*, *>)
        val entry = JSONObject(read["entry"] as Map<*, *>)
        val item = JSONObject()
            .put("id", event.getString("id"))
            .put("kind", WidgetPlan.EVENT)
            .put("event", event)
            // For the list in the widget, until the app has the event.
            .putOpt("entry", (read["row"] as Map<*, *>?)?.let(::JSONObject))
            .put("reminders", JSONArray(read["reminders"] as List<*>))
        val app = applicationContext
        val text = getString(R.string.quick_saved, read["title"], read["when"])
        CareReceiver.work.execute {
            val isSaved = try {
                WidgetReceiver.addEvent(app, item, entry)
                true
            } catch (e: Exception) {
                Log.w(TAG, "Saving a new event failed", e)
                false
            }
            runOnUiThread {
                Toast.makeText(
                    app, if (isSaved) text else getString(R.string.quick_failed), Toast.LENGTH_LONG
                ).show()
                if (isSaved) finish() else isSaving = false
            }
        }
    }

    // How it looks

    private fun style() {
        val density = resources.displayMetrics.density
        fun font(name: String): Typeface? = try {
            Typeface.createFromAsset(assets, "flutter_assets/assets/google_fonts/Poppins-$name.ttf")
        } catch (_: RuntimeException) {
            null
        }
        val bold = font("Bold")
        val semiBold = font("SemiBold")
        val regular = font("Regular")
        findViewById<TextView>(R.id.quick_title).typeface = bold
        findViewById<TextView>(R.id.quick_when).typeface = regular
        findViewById<Button>(R.id.quick_date).typeface = semiBold
        line.typeface = regular
        save.typeface = semiBold
        val accent = 0xFF000000.toInt() or colours.accent
        line.background = GradientDrawable().apply {
            cornerRadius = 18 * density
            setColor(getColor(R.color.quick_field))
            setStroke((2 * density).toInt(), accent)
        }
        save.background = GradientDrawable().apply {
            cornerRadius = 18 * density
            setColor(accent)
        }
        paintCard(colours.accent)
    }

    private fun paintCard(color: Int) {
        card.background = WaveCard(0xFF000000.toInt() or color, resources.displayMetrics.density)
    }

    /** Above the keyboard and the bar of the phone, and not too wide on a tablet. */
    private fun makeRoom() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        val sheet = findViewById<View>(R.id.quick_sheet)
        val outside = findViewById<View>(R.id.quick_outside)
        val density = resources.displayMetrics.density
        ViewCompat.setOnApplyWindowInsetsListener(outside) { view, insets ->
            val bars = insets.getInsets(
                WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout()
            )
            val keyboard = insets.getInsets(WindowInsetsCompat.Type.ime())
            view.setPadding(bars.left, bars.top, bars.right, keyboard.bottom)
            sheet.setPadding(0, 0, 0, if (keyboard.bottom > 0) 0 else bars.bottom)
            WindowInsetsCompat.CONSUMED
        }
        outside.addOnLayoutChangeListener { _, left, _, right, _, _, _, _, _ ->
            val width = min(right - left, (560 * density).toInt())
            if (right > left && sheet.layoutParams.width != width) {
                sheet.post {
                    sheet.layoutParams = (sheet.layoutParams as ViewGroup.LayoutParams)
                        .also { it.width = width }
                }
            }
        }
    }

    companion object {
        private const val TAG = "EventCounter"
        private const val DATE = "date"

        /** Longer than a slow phone needs, in milliseconds. */
        private const val START_TIME = 10_000L
        private const val ANSWER_TIME = 3_000L
    }
}

import java.io.FileInputStream
import java.util.Properties
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseSigning = keystorePropertiesFile.exists()
val enableCodeShrinking =
    (project.findProperty("eventCounter.release.enableCodeShrinking") as String?)
        ?.toBooleanStrictOrNull()
        ?: false

if (hasReleaseSigning) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.mvrk.event_counter"
    // Required by flutter_local_notifications; newer than Flutter's default.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.mvrk.event_counter"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = rootProject.file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    packaging {
        jniLibs {
            // Compressed, which makes the download about half as large. Android unpacks
            // them when it installs the app, so that takes some more storage.
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = enableCodeShrinking
            isShrinkResources = enableCodeShrinking
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig =
                if (hasReleaseSigning) signingConfigs.getByName("release")
                else signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

if (!hasReleaseSigning) {
    val requestedTasks = gradle.startParameter.taskNames.joinToString(" ").lowercase()
    if (requestedTasks.contains("release")) {
        throw GradleException(
            "Release signing is not configured. Create android/key.properties from android/key.properties.example.",
        )
    }
}

flutter {
    source = "../.."
}

// Makes a small APK for each type of processor out of one that has them all, so
// that the app in it is the one that was tested. Unlike "--split-per-abi", this
// keeps the version code: with another one, going back to an APK for all phones
// would count as a downgrade.
// gradlew :app:splitApk -Papk=<file> -Pout=<folder> -Prelease=<1.4.3>
tasks.register("splitApk") {
    doLast {
        val apk = rootProject.file(project.property("apk")!!)
        val out = rootProject.file(project.property("out")!!).apply { mkdirs() }
        val version = project.property("release")
        val key = android.signingConfigs.getByName("release")
        val tools = android.sdkDirectory.resolve("build-tools").listFiles()!!
            .maxByOrNull { dir ->
                dir.name.split(".").map { it.toIntOrNull() ?: 0 }
                    .fold(0L) { sum, part -> sum * 1000 + part }
            }!!
        fun run(vararg command: String) {
            val process = ProcessBuilder(*command).redirectErrorStream(true).apply {
                environment()["STORE_PASSWORD"] = key.storePassword
                environment()["KEY_PASSWORD"] = key.keyPassword
            }.start()
            val answer = process.inputStream.bufferedReader().readText()
            if (process.waitFor() != 0) throw GradleException(answer)
        }
        val processors = mapOf(
            "arm64-v8a" to "arm64",
            "armeabi-v7a" to "arm32",
            "x86_64" to "x86_64",
        )
        // Plugins bring code for all processors even if the app was built for one.
        // Phones would install such a part, but the app in it could not start.
        ZipFile(apk).use { zip ->
            for (folder in processors.keys) {
                for (code in listOf("libapp.so", "libflutter.so")) {
                    if (zip.getEntry("lib/$folder/$code") == null) {
                        throw GradleException(
                            "$apk has no $code for $folder. " +
                                "Build it with: flutter build apk --release",
                        )
                    }
                }
            }
        }
        for ((folder, name) in processors) {
            val unsigned = temporaryDir.resolve("$name-unsigned.apk")
            val aligned = temporaryDir.resolve("$name-aligned.apk")
            val result = out.resolve("event-counter-$name-$version.apk")
            ZipFile(apk).use { from ->
                ZipOutputStream(unsigned.outputStream()).use { to ->
                    for (entry in from.entries()) {
                        if (entry.name.startsWith("lib/") &&
                            !entry.name.startsWith("lib/$folder/")
                        ) {
                            continue
                        }
                        val copy = ZipEntry(entry.name)
                        copy.method = entry.method
                        copy.time = entry.time
                        if (entry.method == ZipEntry.STORED) {
                            copy.size = entry.size
                            copy.crc = entry.crc
                        }
                        to.putNextEntry(copy)
                        from.getInputStream(entry).use { it.copyTo(to) }
                        to.closeEntry()
                    }
                }
            }
            val exe = if (File.separatorChar == '\\') ".exe" else ""
            run(
                tools.resolve("zipalign$exe").path,
                "-f", "-P", "16", "4", unsigned.path, aligned.path,
            )
            run(
                File(System.getProperty("java.home"), "bin/java$exe").path,
                "-jar", tools.resolve("lib/apksigner.jar").path, "sign",
                "--ks", key.storeFile!!.path,
                "--ks-key-alias", key.keyAlias!!,
                "--ks-pass", "env:STORE_PASSWORD",
                "--key-pass", "env:KEY_PASSWORD",
                "--v4-signing-enabled", "false",
                "--out", result.path, aligned.path,
            )
            println("${result.name}: ${result.length()} bytes")
        }
    }
}

dependencies {
    // From 1.17 on it has what live notifications need.
    implementation("androidx.core:core:1.18.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    testImplementation("junit:junit:4.13.2")
    // Outside a phone, Android's own org.json only throws.
    testImplementation("org.json:json:20250517")
}

import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The Play upload key (android/key.properties, never committed; the key itself is in important/).
// Without it a release build is signed with the debug key, which runs on an emulator and which
// Google Play refuses.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }

// The phone check's two prepared recordings (integration_test/audio), copied in only for
// --dart-define=PHONE_CHECK=true, and only into debug and profile builds: a release build never
// carries them, whatever it is told, and any other build has an empty folder (PhoneCheck.kt).
// From PR #3 (OsintOwl). A File, not a Provider: AGP refuses a Provider in sourceSets.
val phoneCheckRoot = File(layout.buildDirectory.get().asFile, "generated/phoneCheckAssets")
val phoneCheck = (findProperty("dart-defines") as? String).orEmpty()
    .split(',')
    .filter { it.isNotEmpty() }
    .mapNotNull { runCatching { String(Base64.getDecoder().decode(it)) }.getOrNull() }
    .any { it == "PHONE_CHECK=true" }
val phoneCheckAudio = file("../../integration_test/audio")
val bundlePhoneCheckAudio = tasks.register("bundlePhoneCheckAudio") {
    val enabled = phoneCheck
    val src = phoneCheckAudio
    val dst = phoneCheckRoot
    inputs.property("phoneCheck", enabled)
    if (enabled) inputs.dir(src)
    outputs.dir(dst)
    doLast {
        dst.deleteRecursively()
        dst.mkdirs()
        if (enabled) {
            val out = File(dst, "phone_check").apply { mkdirs() }
            for (name in listOf("en.m4a", "es.m4a")) File(src, name).copyTo(File(out, name), overwrite = true)
        }
    }
}

android {
    namespace = "dev.summitstudio.uponthyhead"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The iPhone app's bundle id (dev.summitstudio.uponThyHead), in Android's lower case.
        // Fixed for ever once the app is on Google Play.
        applicationId = "dev.summitstudio.uponthyhead"
        // Android 13 (the owner's ruling, 2026-11-16; docs/android-plan.md 11.1).
        minSdk = 33
        // Google Play's requirement from 31 August 2026 (android-plan.md 8.4).
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // 64-bit only. The speech engine (jniLibs) is built for arm64 and x86_64; a 32-bit-only
        // phone could install the app and never write a word, so Google Play is not to offer it there.
        ndk { abiFilters += listOf("arm64-v8a", "x86_64") }
    }

    // A plugin's build hook still puts its own 32-bit library in; one stray file would make Play
    // offer the app to 32-bit phones, where it could not start.
    packaging { jniLibs { excludes += listOf("lib/armeabi-v7a/**", "lib/x86/**") } }

    signingConfigs {
        create("upload") {
            if (keystorePropertiesFile.exists()) {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    testOptions { unitTests.isReturnDefaultValues = true }

    for (type in listOf("debug", "profile")) sourceSets.maybeCreate(type).assets.srcDir(phoneCheckRoot)

    buildTypes {
        release {
            // Our upload key; Google Play signs again with its own key before a phone gets the app.
            signingConfig = signingConfigs.getByName(if (keystorePropertiesFile.exists()) "upload" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")

    // Play Integrity, standard request: proof that a link request comes from this app (ProofChannel.kt)
    implementation("com.google.android.play:integrity:1.4.0")
}

flutter {
    source = "../.."
}

tasks.named("preBuild").configure { dependsOn(bundlePhoneCheckAudio) }
tasks.configureEach {
    if (name.startsWith("merge") && name.endsWith("Assets")) dependsOn(bundlePhoneCheckAudio)
}

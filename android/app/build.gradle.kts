import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The Firebase project that brings messages to the phone. Without its file the
// app is built too, and the messages are in its bell only. See
// docs/PHONE_NOTIFICATIONS.md.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// The key that signs the app for the store stays outside the repository:
// android/key.properties tells where it is. See docs/ANDROID_RELEASE.md.
val releaseKeyFile = rootProject.file("key.properties")
val releaseKey = Properties().apply {
    if (releaseKeyFile.exists()) releaseKeyFile.reader().use { load(it) }
}

fun releaseKey(name: String): String =
    releaseKey.getProperty(name)?.trim()?.takeIf { it.isNotEmpty() }
        ?: throw GradleException("$name is missing in $releaseKeyFile")

android {
    namespace = "com.scoutly.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.scoutly.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseKeyFile.exists()) {
            create("release") {
                storeFile = rootProject.file(releaseKey("storeFile"))
                storePassword = releaseKey("storePassword")
                keyAlias = releaseKey("keyAlias")
                // A key made by keytool has the password of its store.
                keyPassword = releaseKey("storePassword")
            }
        }
    }

    buildTypes {
        debug {
            manifestPlaceholders["usesCleartextTraffic"] = "true"
        }
        release {
            manifestPlaceholders["usesCleartextTraffic"] = "false"
            // Without the key, `flutter run --release` still works, but the
            // store's bundle is not built; see below.
            signingConfig = signingConfigs.getByName(
                if (releaseKeyFile.exists()) "release" else "debug")
        }
    }
}

// Google Play refuses a bundle signed with the debug key, so say it before the
// long build.
gradle.taskGraph.whenReady {
    if (!releaseKeyFile.exists() && hasTask(":app:bundleRelease")) {
        throw GradleException(
            "The app bundle needs the release key: $releaseKeyFile is missing. " +
                "See docs/ANDROID_RELEASE.md.")
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}

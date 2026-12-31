plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // NOTE: "kotlin-android" removed — AGP 9.0+ has built-in Kotlin support
    // and the old plugin is incompatible with the new DSL.
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.hyviun_admin_app"
    compileSdk = flutter.compileSdkVersion

    // Set once only (the last assignment wins, so the old duplicate was ignored).
    // If Gradle complains this NDK is missing, replace with: flutter.ndkVersion
    ndkVersion = "26.3.11579264"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    // NOTE: kotlinOptions {} removed — migrated to top-level kotlin { compilerOptions {} } below.

    defaultConfig {
        // Must match the package name in the Google Cloud Android OAuth client
        // and in the Firebase Android app.
        applicationId = "com.example.hyviun_admin_app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own release signing config before publishing.
            // Signing with the debug keys for now, so `flutter run --release` works.
            // When you switch to a real keystore, add its SHA-1 to the Android
            // OAuth client in Google Cloud too.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
    }
}

flutter {
    source = "../.."
}
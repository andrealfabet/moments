import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing (spec 019). CI passes the key through environment variables
// (from GitHub Secrets); a local build may use android/key.properties instead.
// Neither the keystore nor its passwords are ever committed.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

fun signingValue(env: String, key: String): String? =
    System.getenv(env)?.takeIf { it.isNotBlank() } ?: keyProperties.getProperty(key)

val releaseStoreFile = signingValue("MOMENTS_KEYSTORE_PATH", "storeFile")

android {
    namespace = "com.momentsdiary.moments"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Replace with the final ID before the Play Store release.
        applicationId = "com.momentsdiary.moments"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Android 8.0+: fully vector adaptive icon, no legacy PNGs.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                storeFile = file(releaseStoreFile)
                storePassword = signingValue("MOMENTS_KEYSTORE_PASSWORD", "storePassword")
                keyAlias = signingValue("MOMENTS_KEY_ALIAS", "keyAlias")
                keyPassword = signingValue("MOMENTS_KEY_PASSWORD", "keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // The same release key for every build, so a new APK installs over
            // the old one and keeps the data. Without a key (e.g. a pull request
            // from a fork) the build falls back to the debug key.
            signingConfig = if (releaseStoreFile != null) {
                signingConfigs.getByName("release")
            } else {
                logger.warn("moments: no release key configured, signing with the debug key")
                signingConfigs.getByName("debug")
            }
            // Lightweight: strip unused code and resources.
            isMinifyEnabled = true
            isShrinkResources = true
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

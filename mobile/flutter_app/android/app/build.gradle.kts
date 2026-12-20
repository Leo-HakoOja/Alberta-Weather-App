import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Upload-key signing. Codemagic exports CM_KEYSTORE_* when the workflow names a
// keystore_ref; a local build reads android/key.properties (git-ignored). With
// neither, release falls back to the debug key so `flutter run --release` still
// works; Play rejects debug-signed bundles, so that build cannot ship by mistake.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) FileInputStream(f).use { load(it) }
}
val ciKeystore: String? = System.getenv("CM_KEYSTORE_PATH")
val hasUploadKey = ciKeystore != null || keystoreProperties.getProperty("storeFile") != null

android {
    namespace = "ca.hakooja.albertaweather"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Matches the iOS bundle id.
        applicationId = "ca.hakooja.albertaweather"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasUploadKey) {
            create("release") {
                if (ciKeystore != null) {
                    storeFile = file(ciKeystore)
                    storePassword = System.getenv("CM_KEYSTORE_PASSWORD")
                    keyAlias = System.getenv("CM_KEY_ALIAS")
                    // The upload key is a PKCS12 store made with openssl: its key
                    // password is always the store password. Codemagic verifies
                    // the store password on upload; the separate key-password
                    // field is not checked and a typo there breaks signing.
                    keyPassword = System.getenv("CM_KEYSTORE_PASSWORD")
                } else {
                    storeFile = file(keystoreProperties.getProperty("storeFile"))
                    storePassword = keystoreProperties.getProperty("storePassword")
                    keyAlias = keystoreProperties.getProperty("keyAlias")
                    keyPassword = keystoreProperties.getProperty("keyPassword")
                }
            }
        }
    }

    // AGP 9.3's lint crashes on url_launcher_android (NoSuchMethodError on
    // List.removeLast, a lint bug). The release-time lint pass is advisory;
    // skipping it changes nothing in the bundle.
    lint {
        checkReleaseBuilds = false
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "release" else "debug")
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

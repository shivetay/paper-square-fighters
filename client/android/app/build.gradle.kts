import java.util.Properties

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Klucz wysyłania do Google Play (upload key, docs/WYDANIE.md). W CI ze zmiennych środowiska
// (sekrety ANDROID_UPLOAD_*), lokalnie z android/key.properties (w .gitignore). Bez klucza build
// release podpisuje się kluczem debug, żeby `flutter run --release` działał; takiego AAB Google Play
// nie przyjmie, a release.yml sprawdza sekrety przed budową.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

fun signingValue(env: String, prop: String): String? =
    System.getenv(env)?.takeIf { it.isNotBlank() } ?: keyProperties.getProperty(prop)

val uploadStoreFile = signingValue("ANDROID_UPLOAD_KEYSTORE_PATH", "storeFile")
val uploadKeyAlias = signingValue("ANDROID_UPLOAD_KEY_ALIAS", "keyAlias")
val uploadKeyPassword = signingValue("ANDROID_UPLOAD_KEY_PASSWORD", "keyPassword")
// Keystore z keytool -genkeypair ma zwykle to samo hasło do magazynu i do klucza.
val uploadStorePassword = signingValue("ANDROID_UPLOAD_STORE_PASSWORD", "storePassword") ?: uploadKeyPassword
val hasUploadKey = listOf(uploadStoreFile, uploadKeyAlias, uploadKeyPassword).all { !it.isNullOrBlank() }

android {
    namespace = "com.papersquare.paper_square_fighters"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.papersquare.paper_square_fighters"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Wersja z pubspec.yaml (X.Y.Z+N), N = MAJOR*10000 + MINOR*100 + PATCH (tools/version.py).
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "Paper Square Fighters"
        // Identyfikator aplikacji AdMob: testowy od Google, prawdziwy tylko w release (ADR 0016).
        manifestPlaceholders["adMobAppId"] = "ca-app-pub-3940256099942544~3347511713"
    }

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = file(uploadStoreFile!!)
                storePassword = uploadStorePassword
                keyAlias = uploadKeyAlias
                keyPassword = uploadKeyPassword
            }
        }
    }

    buildTypes {
        // Debug APK dla testerów: osobna aplikacja obok wersji ze sklepu.
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
            manifestPlaceholders["appLabel"] = "PSF debug"
        }
        release {
            manifestPlaceholders["adMobAppId"] = "ca-app-pub-2144729765788406~4667260783"
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "upload" else "debug")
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

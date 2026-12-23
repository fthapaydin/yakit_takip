import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Mağaza anahtarı: android/key.properties (git'e girmez) storeFile, storePassword,
// keyAlias ve keyPassword satırlarını içerir. Nasıl oluşturulur: specs/24.
val storeKey = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "com.yakittakip.yakit_takip"
    // flutter_local_notifications 23 → androidx.core 1.19 en az API 37 ile derlenmeli.
    // Yalnızca derleme SDK'sı; targetSdk (çalışma davranışı) değişmez.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications zamanlanmış bildirimler için gerekli
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Mağazadaki ilk yayından sonra değiştirilemez.
        applicationId = "com.yakittakip.yakit_takip"
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (!storeKey.isEmpty()) {
            create("store") {
                storeFile = rootProject.file(storeKey.getProperty("storeFile"))
                storePassword = storeKey.getProperty("storePassword")
                keyAlias = storeKey.getProperty("keyAlias")
                keyPassword = storeKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Anahtar yoksa deneme anahtarı: telefona kurulur ama mağaza kabul etmez.
            signingConfig = signingConfigs.getByName(if (storeKey.isEmpty()) "debug" else "store")
            proguardFiles("proguard-rules.pro")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

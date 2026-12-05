plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val smrpGame = findProject(":smrp_game")
if (smrpGame != null) {
    dependencies { add("implementation", smrpGame) }
}

android {
    namespace = "com.athloncity.athlon_launcher"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    if (smrpGame != null) {
        packaging.jniLibs.useLegacyPackaging = true
        // ShadowHook is seen both through Prefab and through its Android library.
        packaging.jniLibs.pickFirsts.add("**/libshadowhook.so")
    }

    defaultConfig {
        applicationId = "com.athloncity.athlon_launcher"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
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

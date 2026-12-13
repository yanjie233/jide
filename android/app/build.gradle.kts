plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

val appVersion = rootProject.file("../pubspec.yaml").readLines()
    .first { it.trimStart().startsWith("version:") }
    .substringAfter(":").trim().split("+")
require(appVersion.size == 2) { "pubspec.yaml must contain version: name+code" }

android {
    namespace = "top.yanjie233.jide"
    compileSdk = flutter.compileSdkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }
    defaultConfig {
        applicationId = "top.yanjie233.jide"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = appVersion[1].toInt()
        versionName = appVersion[0]
        ndk {
            // Match dependency JNI libraries to the Flutter AOT targets.
            val targetAbis = mapOf(
                "android-arm" to "armeabi-v7a",
                "android-arm64" to "arm64-v8a",
                "android-x64" to "x86_64",
            )
            abiFilters.clear()
            abiFilters.addAll(
                providers.gradleProperty("target-platform").orElse("android-arm64")
                    .get().split(",").map { targetAbis.getValue(it.trim()) },
            )
        }
    }
    packaging {
        jniLibs {
            // This delivery is for arm64 phones. Exclude transitive x86/32-bit JNI
            // libraries too; Flutter's target-platform flag alone does not filter them.
            excludes += setOf(
                "**/armeabi-v7a/**",
                "**/x86/**",
                "**/x86_64/**",
            )
            // Android extracts native libs at install time.
            useLegacyPackaging = true
        }
    }
    signingConfigs.getByName("debug") {
        enableV1Signing = true
        enableV2Signing = true
        enableV3Signing = true
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

fun computeVersionCode(versionName: String?, explicitVersionCode: Int): Int {
    val parts = versionName
        ?.substringBefore('+')
        ?.substringBefore('-')
        ?.split('.')
        ?.mapNotNull { it.toIntOrNull() }
        .orEmpty()
    val semverCode = when {
        parts.size >= 3 -> parts[0] * 10000 + parts[1] * 100 + parts[2]
        parts.size == 2 -> parts[0] * 10000 + parts[1] * 100
        else -> 1
    }
    return maxOf(explicitVersionCode, semverCode)
}

android {
    namespace = "com.angyorg.butterfly"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        resValues = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.angyorg.butterfly"
        minSdk = 34
        targetSdk = flutter.targetSdkVersion
        versionCode = computeVersionCode(flutter.versionName, flutter.versionCode)
        versionName = flutter.versionName
    }

    flavorDimensions += "capture"
    productFlavors {
        create("standard") {
            dimension = "capture"
            buildConfigField("boolean", "SUPPORTS_NOTIFICATION_CAPTURE", "false")
        }
        create("auto") {
            dimension = "capture"
            buildConfigField("boolean", "SUPPORTS_NOTIFICATION_CAPTURE", "true")
        }
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        getByName("debug") {
            resValue("string", "app_name", "Red Cracker (Dev)")
            applicationIdSuffix = ".dev"
        }
        getByName("release") {
            resValue("string", "app_name", "Red Cracker")
            isMinifyEnabled = true
            isShrinkResources = true
            ndk {
                abiFilters += listOf("arm64-v8a")
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            val allowDebugSignedRelease =
                project.findProperty("allowDebugSignedRelease")?.toString()?.toBoolean() == true
            val isReleaseTaskRequested = gradle.startParameter.taskNames.any {
                it.contains("Release", ignoreCase = true)
            }
            if (!keystorePropertiesFile.exists() && isReleaseTaskRequested && !allowDebugSignedRelease) {
                throw GradleException(
                    "Release signing requires apps/mobile/android/key.properties " +
                        "(or pass -PallowDebugSignedRelease=true for local dry-runs).",
                )
            }
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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
    // On-device AI Core (Gemini Nano) via ML Kit GenAI Prompt API (API 26+).
    // Pinned to 1.0.0-beta2 (AICore feature 636) to avoid the beta3-beta5
    // regression (googlesamples/mlkit#1061) that requests unprovisioned feature 648
    // on shipping Qualcomm/nano-v3 production AICore builds.
    implementation("com.google.mlkit:genai-prompt:1.0.0-beta2")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.1")
    // Native Google Play Services QR code scanner (no camera permission needed).
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
    // On-device QR decoding from uploaded wallet QR images (ZXing instant local
    // decoder + Google Play Services ML Kit fallback for tricky/angled photos).
    implementation("com.google.zxing:core:3.5.3")
    implementation("com.google.android.gms:play-services-mlkit-barcode-scanning:18.3.1")
}

subprojects {
    afterEvaluate {
        if (plugins.hasPlugin("com.android.library")) {
            configure<com.android.build.gradle.LibraryExtension> {
                compileSdk = 36 // Must be 35 for modern permissions
                if (namespace.isNullOrBlank()) {
                    val safeGroup = project.group.toString()
                    namespace = if (safeGroup.isNotBlank()) safeGroup else "com.example.${project.name.replace("-", "_")}"
                }
            }
        }
    }
}

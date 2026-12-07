import groovy.json.JsonSlurper
import java.util.Properties
import java.io.File

plugins {
    id("com.android.application")
    // Built-in Kotlin（AGP 9+）：不再应用 org.jetbrains.kotlin.android。
    // The Flutter Gradle Plugin must be applied after the Android Gradle plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

repositories {
    maven {
        url = uri(findRustlsPlatformVerifierProject())
        metadataSources {
            artifact()
            mavenPom()
        }
    }
}

fun findRustlsPlatformVerifierProject(): String {
    val dependencyText = providers.exec {
        workingDir = File(project.rootDir, "../")
        commandLine(
            "cargo",
            "metadata",
            "--format-version",
            "1",
            "--filter-platform",
            "aarch64-linux-android",
            "--manifest-path",
            "rust/Cargo.toml",
        )
    }.standardOutput.asText.get()

    val dependencyJson = JsonSlurper().parseText(dependencyText) as Map<*, *>
    val packages = dependencyJson["packages"] as List<*>
    val manifestPath = packages
        .mapNotNull { it as? Map<*, *> }
        .first { it["name"] == "rustls-platform-verifier-android" }["manifest_path"] as String

    return File(File(manifestPath).parentFile, "maven").path
}

val personalBuild = providers.gradleProperty("personalBuild").orNull == "true"
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (!personalBuild && keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.zephyr.breeze"
    // androidx.core 1.19.0 起要求依赖方至少用 API 37 编译（AAR metadata 校验）
    compileSdk = 37
    ndkVersion = "29.0.14206865"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
        isCoreLibraryDesugaringEnabled = true
    }

    java {
        toolchain {
            languageVersion.set(JavaLanguageVersion.of(21))
        }
    }

    defaultConfig {
        // sentry v10 原生层要求 API 26+，Flutter 默认 24 会导致 release 构建失败
        applicationId = if (personalBuild) "com.zephyr.breeze.soutu" else "com.zephyr.breeze"
        if (personalBuild) {
            ndk {
                abiFilters.clear()
                abiFilters.add("arm64-v8a")
            }
        }
        manifestPlaceholders["appLabel"] = if (personalBuild) "Breeze 搜图个人版" else "Breeze"
        manifestPlaceholders["appLaunchMode"] = if (personalBuild) "singleTask" else "singleTop"
        minSdk = 26
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (personalBuild) {
                keyAlias = System.getenv("BREEZE_PERSONAL_KEY_ALIAS")
                keyPassword = System.getenv("BREEZE_PERSONAL_KEY_PASSWORD")
                storeFile = System.getenv("BREEZE_PERSONAL_KEYSTORE")?.let { file(it) }
                storePassword = System.getenv("BREEZE_PERSONAL_STORE_PASSWORD")
            } else {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { project.file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs["release"]
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    packaging {
        jniLibs {
            // 等价于原来的 android:extractNativeLibs="true"（AGP 9 已禁止在
            // manifest 里写该属性）：waifu2x CLI 的 .so 必须解包到
            // nativeLibraryDir 才能被 Process.run 直接执行。
            useLegacyPackaging = true
        }
    }
}

// kotlinOptions 在 Kotlin 2.2+ 已废弃，改用 compilerOptions
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_21
    }
}

flutter {
    source = "../.."
}

//configurations.all {
//    resolutionStrategy {
//        force("androidx.core:core:1.16.0")
//        force("androidx.core:core-ktx:1.16.0")
//    }
//}

dependencies {
    // 添加核心库脱糖依赖
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    implementation("rustls:rustls-platform-verifier:0.1.1")
}

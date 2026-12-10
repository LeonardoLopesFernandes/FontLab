plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val rootProj = rootProject
val keyFile = rootProj.file("key.properties")
val keyProps: Map<String, String> = if (keyFile.exists()) {
    keyFile.readLines().mapNotNull { line ->
        val i = line.indexOf('=')
        if (i < 0) null else line.substring(0, i).trim() to line.substring(i + 1).trim()
    }.toMap()
} else emptyMap()

android {
    namespace = "io.fontlab.fontlab"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.fontlab.fontlab"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyProps.isNotEmpty()) {
            create("release") {
                storeFile = rootProj.file(keyProps["storeFile"]!!)
                storePassword = keyProps["storePassword"]
                keyAlias = keyProps["keyAlias"]
                keyPassword = keyProps["keyPassword"]
                val tipoLoja = keyProps["storeType"]
                if (!tipoLoja.isNullOrEmpty()) {
                    storeType = tipoLoja
                }
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keyProps.isNotEmpty()) {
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

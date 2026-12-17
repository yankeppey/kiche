plugins {
    alias(libs.plugins.androidApplication)
    alias(libs.plugins.kotlinAndroid)
    alias(libs.plugins.composeCompiler)
}

// Pure Android application. Depends on the KMP :example:shared module for the UI.
// kotlinAndroid is required because the repo sets android.builtInKotlin=false.

android {
    namespace = "eu.buney.kiche.example"
    compileSdk = libs.versions.android.compileSdk.get().toInt()
    // androidx.compose 1.13 (pulled in by Compose Multiplatform 1.13) requires compiling
    // against API 37.1+. Only the example modules consume Compose, so the published library
    // modules stay on plain compileSdk 37.
    compileSdkMinor = libs.versions.android.compileSdkMinor.get().toInt()

    defaultConfig {
        applicationId = "eu.buney.kiche.example"
        minSdk = libs.versions.android.minSdk.get().toInt()
        targetSdk = libs.versions.android.targetSdk.get().toInt()
        versionCode = 1
        versionName = libs.versions.kiche.get()
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    jvmToolchain(17)
}

dependencies {
    implementation(project(":example:shared"))
    implementation(libs.androidx.activity.compose)
}

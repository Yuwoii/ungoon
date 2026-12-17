plugins { alias(libs.plugins.android.application) }

android {
    namespace = "ch.phish.ungoon.spike.blocking"
    compileSdk { version = release(libs.versions.compileSdk.get().toInt()) { minorApiLevel = libs.versions.compileSdkMinor.get().toInt() } }
    defaultConfig {
        applicationId = "ch.phish.ungoon.spike.blocking"
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
    }
    flavorDimensions += "target"
    productFlavors {
        create("t36") { dimension = "target"; targetSdk = 36 }
        create("t37") { dimension = "target"; targetSdk = 37 }
    }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
}

dependencies { implementation(libs.androidx.core) }

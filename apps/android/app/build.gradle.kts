import com.android.build.api.variant.BuildConfigField

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.roborazzi)
}

android {
    namespace = "ch.phish.ungoon"
    compileSdk { version = release(libs.versions.compileSdk.get().toInt()) { minorApiLevel = libs.versions.compileSdkMinor.get().toInt() } }
    defaultConfig {
        applicationId = "ch.phish.ungoon"
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
        versionCode = 1
        versionName = "0.1"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        androidResources.localeFilters += listOf("en", "de")
    }
    buildFeatures { compose = true; buildConfig = true }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    testOptions.unitTests {
        isIncludeAndroidResources = true
        all { test ->
            test.maxHeapSize = "2g"
            // Robolectric downloads one Android image per API level: keep it in Gradle's home (cached in CI), not ~/.m2.
            test.systemProperty("maven.repo.local", gradle.gradleUserHomeDir.resolve("caches/robolectric").path)
            // A changed reference picture must run the tests again.
            test.inputs.dir(layout.projectDirectory.dir("src/test/screenshots")).withPropertyName("screenshots").optional()
        }
    }
    dependenciesInfo { includeInApk = false; includeInBundle = false }
    // Store builds are shrunk: the debug-only fakes in :data and everything unused stay out of the APK.
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

// Which server the app talks to: -Ploggout.backendUrl=… -Ploggout.backendKey=… (the publishable key), or the same two
// lines in ~/.gradle/gradle.properties. Never in this public repo. Debug builds use the local test stack of
// `supabase start` without them, as the emulator sees it; its key is the same on every computer.
val localBackend = mapOf(
    "loggout.backendUrl" to "http://10.0.2.2:54321",
    "loggout.backendKey" to "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH",
)

/** A task and not an exception in the value itself: the configuration cache works every value out, used or not. */
abstract class CheckBackend : DefaultTask() {
    /** What is missing. Never the values. */
    @get:Input abstract val missing: ListProperty<String>

    @TaskAction fun check() {
        if (missing.get().isNotEmpty()) throw GradleException("This build needs ${missing.get().joinToString(" and ")}")
    }
}

androidComponents.onVariants { variant ->
    fun given(property: String) = providers.gradleProperty(property).map(String::trim).filter(String::isNotEmpty)
    val isDebug = variant.buildType == "debug"
    fun field(property: String): Provider<BuildConfigField<String>> =
        given(property).orElse(if (isDebug) localBackend.getValue(property) else "")
            .map { BuildConfigField("String", "\"$it\"", null) }
    variant.buildConfigFields?.put("BACKEND_URL", field("loggout.backendUrl"))
    variant.buildConfigFields?.put("BACKEND_KEY", field("loggout.backendKey"))
    if (isDebug) return@onVariants
    val name = variant.name.replaceFirstChar(Char::uppercase)
    val check = tasks.register<CheckBackend>("check${name}Backend") {
        if (!given("loggout.backendUrl").orElse("").get().startsWith("https://")) missing.add("-Ploggout.backendUrl=https://…")
        if (!given("loggout.backendKey").isPresent) missing.add("-Ploggout.backendKey=…")
    }
    tasks.configureEach { if (this.name == "generate${name}BuildConfig") dependsOn(check) }
}

kotlin { compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 } }

dependencies {
    implementation(project(":core"))
    implementation(project(":data"))
    implementation(project(":blocking"))
    implementation(libs.androidx.core)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.compose)
    implementation(libs.androidx.lifecycle.viewmodel)
    implementation(libs.androidx.navigation)
    implementation(libs.androidx.work)
    implementation(libs.kotlinx.coroutines.android)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.compose.tooling.preview)
    debugImplementation(libs.compose.tooling)
    debugImplementation(libs.compose.test.manifest)
    implementation(libs.kotlinx.serialization.json)

    testImplementation(libs.junit4)
    testImplementation(libs.robolectric)
    testImplementation(libs.roborazzi)
    testImplementation(libs.roborazzi.compose)
    testImplementation(platform(libs.compose.bom))
    testImplementation(libs.compose.test.junit4)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.androidx.work.testing)

    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.uiautomator)
}

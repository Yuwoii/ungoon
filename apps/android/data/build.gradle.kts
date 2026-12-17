// Plain Kotlin/JVM: no Android imports here, so the tests run in seconds.
plugins {
    alias(libs.plugins.kotlin.jvm)
    alias(libs.plugins.kotlin.serialization)
}

kotlin {
    jvmToolchain(21)
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
        allWarningsAsErrors = true
    }
}

java { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }

dependencies {
    api(project(":core"))
    api(libs.kotlinx.coroutines)
    implementation(libs.okhttp)
    testImplementation(libs.okhttp.mockwebserver)
    testImplementation(libs.kotlinx.coroutines.test)
    implementation(libs.kotlinx.serialization.json)
    testImplementation(libs.junit4)
}

tasks.test {
    // Shared Swift/Kotlin vectors and the live server replies live outside apps/android.
    val repo = rootDir.resolve("../..").canonicalPath
    inputs.dir("$repo/testvectors").optional().withPropertyName("testvectors")
    inputs.dir("$repo/apps/ios/AppTests/Fixtures/live").withPropertyName("liveAnswers")
    inputs.file("$repo/api/openapi.yaml").withPropertyName("contract")
    systemProperty("ungoon.repo", repo)
}

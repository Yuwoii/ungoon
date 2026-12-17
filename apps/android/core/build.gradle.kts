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

    implementation(libs.kotlinx.serialization.json)
    testImplementation(libs.junit4)
}

// The shared vectors also check InviteCode. It lives in :data, which :core cannot depend on, so the tests compile
// that one file themselves.
val inviteCodeSource = tasks.register<Sync>("inviteCodeSource") {
    from(rootDir.resolve("data/src/main/kotlin")) { include("**/partner/InviteCode.kt") }
    includeEmptyDirs = false
    into(layout.buildDirectory.dir("generated/inviteCode"))
}
kotlin.sourceSets.test { kotlin.srcDir(inviteCodeSource) }

tasks.test {
    // Shared Swift/Kotlin vectors and the live server replies live outside apps/android.
    val repo = rootDir.resolve("../..").canonicalPath
    inputs.dir("$repo/testvectors").withPropertyName("testvectors")
    inputs.file("$repo/apps/ios/App/Resources/helplines.json").withPropertyName("helplines")
    systemProperty("ungoon.repo", repo)
}

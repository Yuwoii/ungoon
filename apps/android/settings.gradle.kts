pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement {
    repositoriesMode = RepositoriesMode.FAIL_ON_PROJECT_REPOS
    repositories { google(); mavenCentral() }
}
rootProject.name = "loggout-android"
include(":core", ":data", ":blocking", ":app")
// Gate 0 spike (proof that blocking works); never shipped.
include(":spikes:blocking", ":spikes:victim", ":spikes:helper")
// The emulator suite of :blocking; never shipped.
include(":blocking-tests")

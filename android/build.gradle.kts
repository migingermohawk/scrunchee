allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Some third-party plugins hardcode a compileSdkVersion that's fallen behind
// their own (or their transitive deps') requirements — not a change on this
// app's own side, they were already this out of date. No compileSdk override
// hook exists in Flutter's plugin loader, so force it post-evaluation
// instead. No fork needed; survives each plugin updating its own version.
//   - os_media_controls (git dep, github.com/edde746/media_controls):
//     hardcodes compileSdkVersion 33, too low for its own transitive androidx
//     deps (androidx.window/fragment/lifecycle etc. need 34+) — surfaced by
//     the BACKLOG-E14 Gradle/AGP/Kotlin bump.
//   - cronet_http (pub.dev dep): hardcodes compileSdkVersion 34, but its own
//     `:jni` dependency now requires 35+ — surfaced by the same E14 bump.
val compileSdkOverrides = setOf("os_media_controls", "cronet_http")
subprojects {
    afterEvaluate {
        if (project.name in compileSdkOverrides) {
            extensions.findByName("android")?.let { androidExt ->
                (androidExt as com.android.build.gradle.BaseExtension).compileSdkVersion(36)
            }
        }
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

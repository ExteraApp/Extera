allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    afterEvaluate {
        val androidExtension =
            extensions.findByName("android") as? com.android.build.gradle.BaseExtension
                ?: return@afterEvaluate
        val pluginCompileSdk =
            androidExtension.compileSdkVersion
                ?.substringAfter("android-")
                ?.toIntOrNull()
                ?: return@afterEvaluate
        if (pluginCompileSdk < 34) {
            // Some Flutter plugins still hardcode outdated compileSdk values in their
            // latest published versions, which breaks dependency AAR metadata checks.
            androidExtension.compileSdkVersion(37)
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

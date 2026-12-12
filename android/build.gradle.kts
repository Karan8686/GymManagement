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
    plugins.withId("com.android.library") {
        extensions.configure<com.android.build.gradle.LibraryExtension> {
            if (namespace == null) {
                val manifestFile = file("src/main/AndroidManifest.xml")
                val manifestPackage = if (manifestFile.exists()) {
                    Regex("""package\s*=\s*["']([^"']+)["']""")
                        .find(manifestFile.readText())
                        ?.groupValues
                        ?.getOrNull(1)
                } else {
                    null
                }
                namespace = manifestPackage
                    ?: project.group.toString().ifEmpty { "com.example.${project.name}" }
            }
        }
        extensions.findByType<com.android.build.api.variant.LibraryAndroidComponentsExtension>()
            ?.finalizeDsl { ext ->
                if ((ext.compileSdk ?: 0) < 34) {
                    ext.compileSdk = 35
                }
            }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
    // home_widget asks for "kotlinx-coroutines-android:1.+", which resolved to
    // 1.12.0-rc01 in Dec 2026: built with Kotlin 2.3, so home_widget no longer
    // compiles against our Kotlin 2.1 plugin. 1.11.0 is the last version that
    // built; lift this only together with the Kotlin Gradle plugin.
    configurations.all {
        resolutionStrategy.eachDependency {
            if (requested.group == "org.jetbrains.kotlinx" &&
                requested.name.startsWith("kotlinx-coroutines-")
            ) {
                useVersion("1.11.0")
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
// Several plugins (home_widget 0.9.0 among them) pin their own module to JVM
// target 1.8 while depending on open version ranges like
// "androidx.work:work-runtime-ktx:2.+". Once such a range resolves to a JVM 11
// artifact the plugin fails with "Cannot inline bytecode built with JVM target
// 11 into bytecode that is being built with JVM target 1.8" — the build breaks
// on its own, with no source change on our side.
//
// Raise the offending modules by name, and move Java and Kotlin together:
// setting just one of the two trades this error for an "Inconsistent JVM-target
// compatibility" failure. Other plugins are left alone — several already build
// at 17, and a blanket override would break them. Add a name here if another
// plugin starts failing the same way.
val modulesNeedingJvm11 = setOf("home_widget")

subprojects {
    if (name !in modulesNeedingJvm11) return@subprojects
    afterEvaluate {
        extensions.findByType<com.android.build.gradle.LibraryExtension>()
            ?.compileOptions {
                sourceCompatibility = JavaVersion.VERSION_11
                targetCompatibility = JavaVersion.VERSION_11
            }
        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>()
            .configureEach {
                kotlinOptions.jvmTarget = JavaVersion.VERSION_11.toString()
            }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

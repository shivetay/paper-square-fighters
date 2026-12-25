allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Crashlytics od 21.1.0 (BoM 35.2.0) wysyła na Androidzie 17+ zrzuty pamięci, a w nich mogą być identyfikator
// urządzenia i token sesji (ADR 0027). BoM 35.1.0 to ostatni bez tej funkcji. Zmienną czytają wtyczki FlutterFire.
extra["FlutterFire"] = mapOf("FirebaseSDKVersion" to "35.1.0")

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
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

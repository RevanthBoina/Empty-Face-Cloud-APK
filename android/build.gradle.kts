allprojects {
    repositories { google(); mavenCentral() }
}

val sharedBuildDirectory = rootProject.layout.buildDirectory.dir("../../build")
rootProject.layout.buildDirectory.value(sharedBuildDirectory)
subprojects {
    project.layout.buildDirectory.value(sharedBuildDirectory.map { it.dir(project.name) })
    project.evaluationDependsOn(":app")
}
tasks.register<Delete>("clean") { delete(rootProject.layout.buildDirectory) }

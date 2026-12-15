import java.io.File

group = "com.never88gone.thlplayer.flutter.thlplayer"
version = "1.0"

buildscript {
    repositories {
        mavenLocal()
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:9.0.1")
    }
}

allprojects {
    repositories {
        mavenLocal()
        maven { url = uri("https://raw.githubusercontent.com/never88gone/THLPlayer/main/maven") }
        google()
        mavenCentral()
    }
}

plugins {
    id("com.android.library")
}

repositories {
    mavenLocal()
    maven { url = uri("https://raw.githubusercontent.com/never88gone/THLPlayer/main/maven") }
    google()
    mavenCentral()
}

val useProjectDep = rootProject.findProject(":thlplayer-java") != null
val localMavenMarker = File(
    System.getProperty("user.home"),
    ".m2/repository/com/never88gone/thlplayer/thlplayer-java/0.0.1/thlplayer-java-0.0.1.aar"
)
val localAndroidJavaDir = file("../../Android/thlplayer-java/src/main/java")
val localCoreBuildDir = file("../../Android/thlplayer-core/build/intermediates/library_jni/release/jni")
val useMavenLocal = !useProjectDep && localMavenMarker.exists()
val useLocalSourceFallback = !useProjectDep && !useMavenLocal && localAndroidJavaDir.exists()

android {
    namespace = "com.never88gone.thlplayer.flutter.thlplayer"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        minSdk = 24
    }

    if (useLocalSourceFallback) {
        sourceSets {
            getByName("main") {
                java.srcDirs("src/main/java", localAndroidJavaDir.absolutePath)
                if (localCoreBuildDir.exists()) {
                    jniLibs.srcDirs(localCoreBuildDir.absolutePath)
                }
            }
        }
    }

    testOptions {
        unitTests.all {
            it.outputs.upToDateWhen { false }

            it.testLogging {
                events("passed", "skipped", "failed", "standardOut", "standardError")
                showStandardStreams = true
            }
        }
    }
}

dependencies {
    if (useProjectDep) {
        implementation(project(":thlplayer-java"))
    } else if (!useLocalSourceFallback) {
        implementation("com.never88gone.thlplayer:thlplayer-java:0.0.1")
    } else {
        implementation("androidx.annotation:annotation:1.7.0")
    }
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.mockito:mockito-core:5.0.0")
}

plugins { id("com.android.application") version "9.0.1" }

android {
    namespace = "app.tabfold"
    compileSdk = 36
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    testOptions { unitTests.isIncludeAndroidResources = true }
    defaultConfig {
        applicationId = "app.tabfold"
        minSdk = 28
        targetSdk = 36
        versionCode = 10
        versionName = "1.0"
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
}

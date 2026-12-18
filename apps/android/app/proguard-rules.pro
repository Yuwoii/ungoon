# R8 rules for the release build. kotlinx.serialization, OkHttp, Compose, WorkManager and AndroidX bring their own
# consumer rules; every serializer here is called by name (`X.serializer()`), so nothing is reached by reflection.
# Manifest components (activities, the blocking service, receivers, workers) are kept by AGP.

# Readable stack traces in the Play console without shipping names: keep line numbers, rename the file attribute.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

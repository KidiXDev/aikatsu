# R8 full mode ignores constructors that a bare -keep doesn't name: Room 2.6's rule loses
# WorkDatabase_Impl.<init> (crash at launch), WorkManager's loses ReleaseWorker.doWork.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.ListenableWorker { <init>(...); }

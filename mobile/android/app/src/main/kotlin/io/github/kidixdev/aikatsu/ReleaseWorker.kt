package io.github.kidixdev.aikatsu

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.work.Constraints
import androidx.work.Data
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/** Sub release alerts: the core (releases.rs) checks followed shows' sources, even with the app closed. */
class ReleaseWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        val data = inputData.getString(DATA) ?: return Result.failure()
        System.loadLibrary("aikatsu_mobile")
        val found = JSONArray(check(data, inputData.getString(VIDEOS) ?: data))
        for (i in 0 until found.length()) notify(found.getJSONObject(i))
        return Result.success()
    }

    private external fun check(dataDir: String, videosDir: String): String

    private fun notify(release: JSONObject) {
        val context = applicationContext
        if (Build.VERSION.SDK_INT >= 33 && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val key = release.getString("key")
        val open = Intent(context, MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse("aikatsu://series?key=" + Uri.encode(key)))
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "Sub releases", NotificationManager.IMPORTANCE_DEFAULT))
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(context)
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_episode)
            .setColor(0xffb22466.toInt())
            .setContentTitle(release.getString("title"))
            .setContentText("Episode ${release.getLong("episode")} is on ${release.getString("source")}")
            .setContentIntent(PendingIntent.getActivity(context, key.hashCode(), open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            .setAutoCancel(true)
            .build()
        manager.notify(key.hashCode(), notification)
    }

    companion object {
        private const val NAME = "releases"
        private const val CHANNEL = "releases"
        private const val DATA = "data"
        private const val VIDEOS = "videos"

        /** Android runs it about every half hour while online, later when the phone is idle. */
        fun schedule(context: Context, dataDir: String, videosDir: String) {
            val request = PeriodicWorkRequest.Builder(ReleaseWorker::class.java, 30, TimeUnit.MINUTES)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .setInputData(Data.Builder().putString(DATA, dataDir).putString(VIDEOS, videosDir).build())
                .build()
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(NAME, ExistingPeriodicWorkPolicy.UPDATE, request)
        }

        fun cancel(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(NAME)
        }
    }
}

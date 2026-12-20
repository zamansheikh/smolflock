package com.silifton.smolflock

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Keeps the app running while this phone is lent to the flock, and shows that it is.
 *
 * The work itself happens in Dart. Android stops this service when the user swipes the
 * app away (`stopWithTask` in the manifest), and nothing restarts it.
 */
class LendingService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            onStopRequested?.invoke()
            stopSelf()
            return START_NOT_STICKY
        }
        val notification = notification(intent?.getStringExtra(EXTRA_TEXT) ?: "")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(ID, notification)
        }
        holdAwake()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        wakeLock?.release()
        wifiLock?.release()
        super.onDestroy()
    }

    /** Other devices must reach this phone while its screen is off. */
    @Suppress("DEPRECATION", "WakelockTimeout")
    private fun holdAwake() {
        if (wakeLock != null) return
        wakeLock = (getSystemService(POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "smolflock:lending")
            .apply { acquire() }
        // Its replacement only works while the app is on screen.
        wifiLock = (applicationContext.getSystemService(WIFI_SERVICE) as WifiManager)
            .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "smolflock:lending")
            .apply { acquire() }
    }

    private fun notification(text: String): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    getString(R.string.lending_channel),
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val immutable = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), immutable,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, LendingService::class.java).setAction(ACTION_STOP), immutable,
        )
        return builder
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(getColor(R.color.coral))
            .setContentTitle(getString(R.string.lending_title))
            .setContentText(text)
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(null, getString(R.string.lending_stop), stop).build(),
            )
            .build()
    }

    companion object {
        private const val ID = 1
        private const val CHANNEL = "lending"
        private const val EXTRA_TEXT = "text"
        private const val ACTION_STOP = "com.silifton.smolflock.STOP"

        /** Called when the user taps Stop in the notification. */
        var onStopRequested: (() -> Unit)? = null

        /** Starts the service, or changes the text of its notification. */
        fun show(context: Context, text: String) {
            val intent = Intent(context, LendingService::class.java).putExtra(EXTRA_TEXT, text)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, LendingService::class.java))
        }
    }
}

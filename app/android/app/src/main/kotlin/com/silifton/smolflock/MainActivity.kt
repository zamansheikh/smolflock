package com.silifton.smolflock

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Connects the Dart code to the lending service and to battery and heat readings. */
class MainActivity : FlutterActivity(), EventChannel.StreamHandler {
    private var events: EventChannel.EventSink? = null
    private var batteryReceiver: BroadcastReceiver? = null
    private var heatListener: PowerManager.OnThermalStatusChangedListener? = null
    private var battery: Intent? = null
    private var multicastLock: WifiManager.MulticastLock? = null

    private val power by lazy { getSystemService(POWER_SERVICE) as PowerManager }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(messenger, "smolflock/status").setStreamHandler(this)
        MethodChannel(messenger, "smolflock/lending").setMethodCallHandler { call, result ->
            when (call.method) {
                "start", "update" -> {
                    LendingService.show(this, call.argument<String>("text") ?: "")
                    result.success(null)
                }
                "stop" -> {
                    LendingService.stop(this)
                    result.success(null)
                }
                "hearOthers" -> {
                    hearOthers(call.arguments as Boolean)
                    result.success(null)
                }
                "phoneName" -> result.success(Build.MODEL)
                "askToNotify" -> {
                    askToNotify()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(messenger, "smolflock/updates").setMethodCallHandler { call, result ->
            when (call.method) {
                "install" -> try {
                    install(File(call.arguments as String))
                    result.success(null)
                } catch (e: ActivityNotFoundException) {
                    result.error("update", "This phone has no installer for updates.", null)
                }
                else -> result.notImplemented()
            }
        }
        LendingService.onStopRequested = { events?.success(mapOf("stop" to true)) }
    }

    /**
     * Opens Android's own installer. It asks the user, and refuses a file that is not
     * signed with the key of this app.
     */
    private fun install(apk: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
        )
    }

    /** To save power, Android hides announcements from apps that do not ask for them. */
    private fun hearOthers(on: Boolean) {
        val lock = multicastLock ?: (applicationContext.getSystemService(WIFI_SERVICE) as WifiManager)
            .createMulticastLock("smolflock:devices")
            .apply { setReferenceCounted(false) }
            .also { multicastLock = it }
        if (on) lock.acquire() else lock.release()
    }

    override fun onDestroy() {
        multicastLock?.release()
        LendingService.onStopRequested = null
        super.onDestroy()
    }

    /** Without this the service still runs, but its notification is hidden. */
    private fun askToNotify() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(permission), 1)
        }
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        events = sink
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                battery = intent
                sendStatus()
            }
        }
        batteryReceiver = receiver
        // The system sends this one, and delivers the latest value at once.
        registerReceiver(receiver, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val listener = PowerManager.OnThermalStatusChangedListener { sendStatus() }
            heatListener = listener
            power.addThermalStatusListener(mainExecutor, listener)
        }
    }

    override fun onCancel(arguments: Any?) {
        batteryReceiver?.let(::unregisterReceiver)
        batteryReceiver = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            heatListener?.let(power::removeThermalStatusListener)
        }
        heatListener = null
        events = null
    }

    private fun sendStatus() {
        val intent = battery ?: return
        val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, 0)
        val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, 100).coerceAtLeast(1)
        events?.success(
            mapOf(
                "battery" to level * 100 / scale,
                "charging" to (intent.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0),
                "celsius" to intent.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) / 10.0,
                "heat" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    power.currentThermalStatus
                } else {
                    0
                },
            ),
        )
    }
}

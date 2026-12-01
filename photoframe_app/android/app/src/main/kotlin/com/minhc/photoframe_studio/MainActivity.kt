package com.minhc.photoframe_studio

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    private val channelName = "com.minhc.photoframe_studio/wifi"
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeCallback: ConnectivityManager.NetworkCallback? = null
    private var boundNetwork: Network? = null
    private var timeoutRunnable: Runnable? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "connectAp" -> {
                        val ssid = call.argument<String>("ssid")?.trim().orEmpty()
                        val password = call.argument<String>("password").orEmpty()
                        val timeoutMs = (call.argument<Int>("timeoutMs") ?: 22000).toLong()
                        if (ssid.isEmpty()) {
                            result.success(false)
                        } else {
                            connectToAp(ssid, password, timeoutMs, result)
                        }
                    }
                    "unbindAp" -> {
                        cleanupNetwork(unbind = true)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun connectToAp(
        ssid: String,
        password: String,
        timeoutMs: Long,
        result: MethodChannel.Result
    ) {
        cleanupNetwork(unbind = false)

        val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val replied = AtomicBoolean(false)

        fun finishOnce(ok: Boolean) {
            if (replied.compareAndSet(false, true)) {
                timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
                timeoutRunnable = null
                mainHandler.post { result.success(ok) }
            }
        }

        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                boundNetwork = network
                cm.bindProcessToNetwork(network)
                finishOnce(true)
            }

            override fun onUnavailable() {
                cleanupNetwork(unbind = true)
                finishOnce(false)
            }

            override fun onLost(network: Network) {
                if (boundNetwork == network) {
                    boundNetwork = null
                    cm.bindProcessToNetwork(null)
                }
            }
        }

        activeCallback = callback
        val runnable = Runnable {
            if (!replied.get()) {
                cleanupNetwork(unbind = true)
                finishOnce(false)
            }
        }
        timeoutRunnable = runnable
        mainHandler.postDelayed(runnable, timeoutMs)

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val specBuilder = WifiNetworkSpecifier.Builder().setSsid(ssid)
                if (password.isNotEmpty()) {
                    specBuilder.setWpa2Passphrase(password)
                }
                val request = NetworkRequest.Builder()
                    .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                    .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    .setNetworkSpecifier(specBuilder.build())
                    .build()
                cm.requestNetwork(request, callback)
            } else {
                connectLegacyWifi(ssid, password)
                val request = NetworkRequest.Builder()
                    .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                    .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    .build()
                cm.requestNetwork(request, callback)
            }
        } catch (_: Exception) {
            cleanupNetwork(unbind = true)
            finishOnce(false)
        }
    }

    @Suppress("DEPRECATION")
    private fun connectLegacyWifi(ssid: String, password: String) {
        val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        if (!wm.isWifiEnabled) {
            wm.isWifiEnabled = true
        }
        val conf = WifiConfiguration().apply {
            SSID = "\"$ssid\""
            if (password.isEmpty()) {
                allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE)
            } else {
                preSharedKey = "\"$password\""
            }
        }
        val netId = wm.addNetwork(conf)
        if (netId != -1) {
            wm.disconnect()
            wm.enableNetwork(netId, true)
            wm.reconnect()
        }
    }

    private fun cleanupNetwork(unbind: Boolean) {
        timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        timeoutRunnable = null

        val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        if (unbind) {
            boundNetwork = null
            cm.bindProcessToNetwork(null)
        }
        activeCallback?.let { cb ->
            try {
                cm.unregisterNetworkCallback(cb)
            } catch (_: Exception) {
            }
        }
        activeCallback = null
    }

    override fun onDestroy() {
        cleanupNetwork(unbind = true)
        super.onDestroy()
    }
}

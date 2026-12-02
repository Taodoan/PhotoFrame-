package com.minhc.photoframe_studio

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.Uri
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    companion object {
        private const val REQ_PICK_BIN = 4102
        private const val MAX_BIN_BYTES = 2 * 1024 * 1024
    }

    private val channelName = "com.minhc.photoframe_studio/wifi"
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeCallback: ConnectivityManager.NetworkCallback? = null
    private var boundNetwork: Network? = null
    private var timeoutRunnable: Runnable? = null
    private var pendingFileResult: MethodChannel.Result? = null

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
                    "pickBinFile" -> {
                        launchBinFilePicker(result)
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

    private fun launchBinFilePicker(result: MethodChannel.Result) {
        if (pendingFileResult != null) {
            result.error("BUSY", "File picker already active", null)
            return
        }
        pendingFileResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
            }
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_PICK_BIN)
        } catch (e: Exception) {
            val cb = pendingFileResult
            pendingFileResult = null
            cb?.error("PICKER_ERROR", e.message, null)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_PICK_BIN) {
            val cb = pendingFileResult
            pendingFileResult = null
            if (cb == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                cb.success(null)
                return
            }
            val uri = data.data!!
            Thread {
                try {
                    val fileName = resolveDisplayName(uri)
                    val bytes = contentResolver.openInputStream(uri)?.use { stream ->
                        val out = java.io.ByteArrayOutputStream()
                        val buf = ByteArray(8192)
                        var total = 0
                        while (true) {
                            val n = stream.read(buf)
                            if (n <= 0) break
                            total += n
                            if (total > MAX_BIN_BYTES) {
                                throw IllegalArgumentException("TOO_LARGE")
                            }
                            out.write(buf, 0, n)
                        }
                        out.toByteArray()
                    }
                    mainHandler.post {
                        if (bytes == null) {
                            cb.success(null)
                        } else {
                            cb.success(mapOf("name" to fileName, "bytes" to bytes))
                        }
                    }
                } catch (e: IllegalArgumentException) {
                    mainHandler.post { cb.error("TOO_LARGE", "File > 2MB", null) }
                } catch (e: Exception) {
                    mainHandler.post { cb.error("READ_ERROR", e.message, null) }
                }
            }.start()
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun resolveDisplayName(uri: Uri): String {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val name = cursor.getString(idx)
                        if (!name.isNullOrBlank()) return name
                    }
                }
            }
        } catch (_: Exception) {
        }
        return "firmware.bin"
    }

    override fun onDestroy() {
        cleanupNetwork(unbind = true)
        super.onDestroy()
    }
}

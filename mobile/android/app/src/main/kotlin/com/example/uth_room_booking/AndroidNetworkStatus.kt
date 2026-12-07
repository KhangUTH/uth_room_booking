package com.example.uth_room_booking

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

internal class AndroidNetworkStatus(context: Context, messenger: BinaryMessenger) :
    EventChannel.StreamHandler {
    private val manager = context.getSystemService(ConnectivityManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private val methods = MethodChannel(messenger, "uth_room_booking/network_status")
    private val changes = EventChannel(messenger, "uth_room_booking/network_status/changes")
    private var callback: ConnectivityManager.NetworkCallback? = null

    init {
        methods.setMethodCallHandler { call, result ->
            if (call.method == "isOnline") result.success(isOnline())
            else result.notImplemented()
        }
        changes.setStreamHandler(this)
    }

    private fun isOnline(): Boolean =
        isValidated(manager.getNetworkCapabilities(manager.activeNetwork))

    private fun isValidated(capabilities: NetworkCapabilities?): Boolean =
        capabilities != null &&
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stopWatching()
        var activeNetwork = manager.activeNetwork
        val listener = object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                val online = isValidated(caps)
                main.post {
                    if (callback !== this) return@post
                    activeNetwork = network
                    events.success(online)
                }
            }

            override fun onLost(network: Network) {
                main.post {
                    if (callback !== this || activeNetwork != network) return@post
                    activeNetwork = null
                    events.success(false)
                }
            }
        }
        manager.registerDefaultNetworkCallback(listener)
        callback = listener
        events.success(isOnline())
    }

    override fun onCancel(arguments: Any?) {
        stopWatching()
    }

    private fun stopWatching() {
        val registered = callback ?: return
        callback = null
        manager.unregisterNetworkCallback(registered)
    }

    fun dispose() {
        stopWatching()
        changes.setStreamHandler(null)
        methods.setMethodCallHandler(null)
    }
}

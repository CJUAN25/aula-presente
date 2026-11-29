package com.juanceron.aulapresente

import android.Manifest
import android.app.Activity
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

internal class AttendanceProximity(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "aula_presente/attendance_proximity")
    private val handler = Handler(Looper.getMainLooper())
    private var permissions: MethodChannel.Result? = null
    private var operation: MethodChannel.Result? = null
    private var advertiser: BluetoothLeAdvertiser? = null
    private var advertising: AdvertiseCallback? = null
    private var scanner: BluetoothLeScanner? = null
    private var scanning: ScanCallback? = null
    private val permissionCode = 8711

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "prepare" -> prepare(call.argument<Boolean>("teacher") == true, result)
                    "advertise" -> advertise(ParcelUuid.fromString(call.argument<String>("uuid")), result)
                    "find" -> find(call.argument<String>("digest").orEmpty(), result)
                    "stop" -> { stop(); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (_: SecurityException) {
                stopRadio()
                operation = null
                result.error("permission", null, null)
            } catch (_: IllegalArgumentException) {
                result.error("invalid", null, null)
            } catch (_: IllegalStateException) {
                stopRadio()
                operation = null
                result.error("bluetooth", null, null)
            }
        }
    }

    private fun prepare(teacher: Boolean, result: MethodChannel.Result) {
        if (!activity.packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE) ||
            (!teacher && !activity.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY))) {
            result.error("unsupported", null, null)
            return
        }
        val required = if (teacher) {
            if (Build.VERSION.SDK_INT >= 31) listOf(Manifest.permission.BLUETOOTH_ADVERTISE) else emptyList()
        } else {
            listOf(Manifest.permission.CAMERA,
                if (Build.VERSION.SDK_INT >= 31) Manifest.permission.BLUETOOTH_SCAN else Manifest.permission.ACCESS_FINE_LOCATION)
        }
        val missing = required.filter { activity.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) { result.success(null); return }
        if (permissions != null) { result.error("busy", null, null); return }
        permissions = result
        activity.requestPermissions(missing.toTypedArray(), permissionCode)
    }

    fun onPermissions(code: Int, grants: IntArray) {
        if (code != permissionCode) return
        val result = permissions ?: return
        permissions = null
        if (grants.isNotEmpty() && grants.all { it == PackageManager.PERMISSION_GRANTED }) result.success(null)
        else result.error("permission", null, null)
    }

    private fun adapter() = activity.getSystemService(BluetoothManager::class.java)?.adapter

    private fun advertise(uuid: ParcelUuid, result: MethodChannel.Result) {
        stop()
        val adapter = adapter()
        val radio = adapter?.bluetoothLeAdvertiser
        if (radio == null) {
            result.error(if (adapter?.isEnabled == true) "unsupported" else "bluetooth", null, null)
            return
        }
        val callback = object : AdvertiseCallback() {
            override fun onStartSuccess(settings: AdvertiseSettings) {
                if (advertising === this) complete(null, keepRadio = true)
            }
            override fun onStartFailure(errorCode: Int) {
                if (advertising === this) complete(null, "advertise_$errorCode")
            }
        }
        advertiser = radio
        advertising = callback
        operation = result
        handler.postDelayed({ if (advertising === callback && operation != null) complete(null, "bluetooth") }, 5_000)
        radio.startAdvertising(
            AdvertiseSettings.Builder().setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
                .setConnectable(false).setTimeout(125_000).build(),
            AdvertiseData.Builder().addServiceUuid(uuid).setIncludeDeviceName(false).build(), callback)
    }

    private fun find(digest: String, result: MethodChannel.Result) {
        stop()
        val radio = adapter()?.bluetoothLeScanner
        if (radio == null) { result.error("bluetooth", null, null); return }
        val callback = object : ScanCallback() {
            override fun onScanFailed(errorCode: Int) {
                handler.post { if (scanning === this) complete(null, "scan_$errorCode") }
            }
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                val uuid = result.scanRecord?.serviceUuids?.firstOrNull {
                    val bytes = MessageDigest.getInstance("SHA-256").digest(it.toString().toByteArray(Charsets.UTF_8))
                    bytes.joinToString("") { byte -> "%02x".format(byte) } == digest
                } ?: return
                handler.post { if (scanning === this) complete(uuid.toString()) }
            }
        }
        scanner = radio
        scanning = callback
        operation = result
        handler.postDelayed({ if (scanning === callback) complete(null, "signal") }, 8_000)
        radio.startScan(null, ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(), callback)
    }

    private fun complete(value: String?, error: String? = null, keepRadio: Boolean = false) {
        val result = operation
        operation = null
        if (!keepRadio) stopRadio()
        if (error != null) result?.error(error, null, null) else result?.success(value)
    }

    private fun stopRadio() {
        scanning?.let { callback -> runCatching { scanner?.stopScan(callback) } }
        advertising?.let { callback -> runCatching { advertiser?.stopAdvertising(callback) } }
        scanning = null
        advertising = null
        scanner = null
        advertiser = null
    }

    fun stop() = complete(null, "stopped")

    fun dispose() {
        stop()
        handler.removeCallbacksAndMessages(null)
        permissions?.error("stopped", null, null)
        permissions = null
        channel.setMethodCallHandler(null)
    }
}

package com.ledgr.ledgr_flutter

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.NoSuchAlgorithmException
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

class MainActivity : FlutterActivity() {
    companion object {
        private const val CRYPTO_CHANNEL = "com.ledgr.erp/crypto"
        private const val PERMISSION_CHANNEL = "com.ledgr.erp/permissions"
        private const val CAMERA_PERMISSION_REQ_CODE = 4401
    }

    private val cryptoExecutor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Opt into clean edge-to-edge system bar insets so Flutter's SafeArea
        // manages top status bar and bottom navigation bar padding with zero overlap.
        WindowCompat.setDecorFitsSystemWindows(window, false)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CRYPTO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "encryptAesGcm" -> {
                        val passphrase = call.argument<String>("passphrase") ?: ""
                        val plainBytes = call.argument<ByteArray>("plainBytes")
                        val salt = call.argument<ByteArray>("salt")
                        val iv = call.argument<ByteArray>("iv")
                        val iterations = call.argument<Int>("iterations") ?: 100000

                        if (plainBytes == null || salt == null || iv == null) {
                            result.error("INVALID_ARGS", "Missing encryption bytes.", null)
                            return@setMethodCallHandler
                        }

                        cryptoExecutor.execute {
                            try {
                                val factory = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                                val spec = PBEKeySpec(passphrase.toCharArray(), salt, iterations, 256)
                                val derivedKey = factory.generateSecret(spec).encoded
                                spec.clearPassword()

                                val keySpec = SecretKeySpec(derivedKey, "AES")
                                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                                cipher.init(Cipher.ENCRYPT_MODE, keySpec, GCMParameterSpec(128, iv))
                                val combined = cipher.doFinal(plainBytes)

                                mainHandler.post { result.success(combined) }
                            } catch (e: NoSuchAlgorithmException) {
                                mainHandler.post {
                                    result.error("UNSUPPORTED_ALG", e.message, null)
                                }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("CRYPTO_FAILED", e.message ?: "Encryption failed.", null)
                                }
                            }
                        }
                    }

                    "decryptAesGcm" -> {
                        val passphrase = call.argument<String>("passphrase") ?: ""
                        val combined = call.argument<ByteArray>("combined")
                        val salt = call.argument<ByteArray>("salt")
                        val iv = call.argument<ByteArray>("iv")
                        val iterations = call.argument<Int>("iterations") ?: 100000

                        if (combined == null || salt == null || iv == null) {
                            result.error("INVALID_ARGS", "Missing decryption bytes.", null)
                            return@setMethodCallHandler
                        }

                        cryptoExecutor.execute {
                            try {
                                val factory = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                                val spec = PBEKeySpec(passphrase.toCharArray(), salt, iterations, 256)
                                val derivedKey = factory.generateSecret(spec).encoded
                                spec.clearPassword()

                                val keySpec = SecretKeySpec(derivedKey, "AES")
                                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                                cipher.init(Cipher.DECRYPT_MODE, keySpec, GCMParameterSpec(128, iv))
                                val plainBytes = cipher.doFinal(combined)

                                mainHandler.post { result.success(plainBytes) }
                            } catch (e: NoSuchAlgorithmException) {
                                mainHandler.post {
                                    result.error("UNSUPPORTED_ALG", e.message, null)
                                }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("CRYPTO_FAILED", e.message ?: "Decryption failed.", null)
                                }
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PERMISSION_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasCameraPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.CAMERA
                        ) == PackageManager.PERMISSION_GRANTED
                        result.success(granted)
                    }

                    "requestCameraPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.CAMERA
                        ) == PackageManager.PERMISSION_GRANTED
                        if (granted) {
                            result.success(true)
                        } else {
                            pendingPermissionResult?.error(
                                "CANCELLED",
                                "Superseded by another permission request.",
                                null
                            )
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.CAMERA),
                                CAMERA_PERMISSION_REQ_CODE
                            )
                        }
                    }

                    "openAppSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null)
                        )
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode == CAMERA_PERMISSION_REQ_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        cryptoExecutor.shutdownNow()
        super.onDestroy()
    }
}

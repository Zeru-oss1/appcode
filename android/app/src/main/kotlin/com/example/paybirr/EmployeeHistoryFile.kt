package com.example.paybirr

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.DataInputStream
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** One local employee history, never included in Android backup or device transfer.
 * Call on the history executor only. Dart must first verify the accepted invitation;
 * the channel also checks Firebase UID and this file checks the encrypted shop/UID.
 */
internal class EmployeeHistoryFile(context: Context, recovery: Boolean = false) {
    private companion object {
        const val MAX_BYTES = 1024 * 1024
        const val IV_BYTES = 12
        const val TAG_BYTES = 16
        const val FORMAT: Byte = 1
    }

    private val keyAlias = if (recovery) "paybirr_employee_recovery_v1" else "paybirr_employee_history_v1"
    private val base = File(context.noBackupFilesDir, "$keyAlias.bin")
    private val file = AtomicFile(base)

    fun read(uid: String, shop: String, eraseOnMismatch: Boolean = true): String? {
        val data = readEnvelope() ?: return null
        if (data.getString("uid") != uid || data.getString("shop") != shop) {
            // Never hand another account/shop's rows to Dart. Only a server-verified
            // scope mismatch erases the file; an offline cached read fails closed.
            if (eraseOnMismatch) erase()
            return null
        }
        return data.getJSONArray("rows").toString()
    }

    fun write(uid: String, shop: String, rows: String) {
        require(rows.length <= MAX_BYTES)
        val plain = JSONObject().put("uid", uid).put("shop", shop)
            .put("rows", JSONArray(rows)).toString().toByteArray(Charsets.UTF_8)
        require(plain.size <= MAX_BYTES)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key(create = true))
        check(cipher.iv.size == IV_BYTES)
        val packet = byteArrayOf(FORMAT) + cipher.iv + cipher.doFinal(plain)
        val stream = file.startWrite()
        try {
            stream.write(packet)
            // Do not acknowledge a write while it is still only in memory.
            stream.fd.sync()
        } catch (e: Exception) {
            file.failWrite(stream)
            throw e
        }
        file.finishWrite(stream)
        // AtomicFile can log (rather than throw) when the rename fails.
        check(readPacket()?.contentEquals(packet) == true)
    }

    fun erase() {
        val keys = keyStore()
        if (keys.containsAlias(keyAlias)) keys.deleteEntry(keyAlias)
        file.delete()
        check(!base.exists() && !File(base.path + ".new").exists() && !File(base.path + ".bak").exists())
    }

    private fun readEnvelope(): JSONObject? {
        val packet = readPacket() ?: return null
        check(packet[0] == FORMAT)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        val offset = 1 + IV_BYTES
        cipher.init(Cipher.DECRYPT_MODE, key(create = false), GCMParameterSpec(8 * TAG_BYTES, packet, 1, IV_BYTES))
        val plain = cipher.doFinal(packet, offset, packet.size - offset)
        return JSONObject(plain.toString(Charsets.UTF_8))
    }

    private fun readPacket(): ByteArray? {
        val input = try {
            file.openRead()
        } catch (e: FileNotFoundException) {
            if (base.exists() || File(base.path + ".bak").exists()) throw e
            return null
        }
        return input.use {
            val size = it.channel.size()
            val overhead = 1L + IV_BYTES + TAG_BYTES
            check(size in overhead..(overhead + MAX_BYTES))
            ByteArray(size.toInt()).also { bytes -> DataInputStream(it).readFully(bytes) }
        }
    }

    private fun keyStore() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun key(create: Boolean): SecretKey {
        val existing = keyStore().getKey(keyAlias, null)
        if (existing is SecretKey) return existing
        check(create && existing == null)
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder(keyAlias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build())
            generateKey()
        }
    }
}

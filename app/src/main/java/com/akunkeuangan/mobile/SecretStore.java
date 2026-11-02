package com.akunkeuangan.mobile;

import android.content.Context;
import android.content.SharedPreferences;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;

import java.nio.ByteBuffer;
import java.security.KeyStore;
import java.util.Arrays;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/** Encrypts the bearer token with an Android Keystore AES/GCM key. */
final class SecretStore {
    private static final String STORE = "akun-keuangan-secret-store";
    private static final String KEY_ALIAS = "akun-keuangan-session-key-v1";
    private static final String TOKEN = "token_gcm_v1";
    private SecretStore() { }

    static void saveToken(Context context, String token) throws Exception {
        if (token == null || token.isEmpty()) { clearToken(context); return; }
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.ENCRYPT_MODE, key());
        byte[] iv = cipher.getIV();
        byte[] encrypted = cipher.doFinal(token.getBytes(java.nio.charset.StandardCharsets.UTF_8));
        ByteBuffer buffer = ByteBuffer.allocate(4 + iv.length + encrypted.length);
        buffer.putInt(iv.length).put(iv).put(encrypted);
        context.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit()
                .putString(TOKEN, android.util.Base64.encodeToString(buffer.array(), android.util.Base64.NO_WRAP)).apply();
    }

    static String getToken(Context context) {
        String stored = context.getSharedPreferences(STORE, Context.MODE_PRIVATE).getString(TOKEN, "");
        if (stored.isEmpty()) return "";
        try {
            byte[] bytes = android.util.Base64.decode(stored, android.util.Base64.DEFAULT);
            ByteBuffer buffer = ByteBuffer.wrap(bytes);
            int ivLength = buffer.getInt();
            if (ivLength < 12 || ivLength > 16 || buffer.remaining() <= ivLength) throw new IllegalStateException("Invalid token ciphertext");
            byte[] iv = new byte[ivLength]; buffer.get(iv);
            byte[] encrypted = new byte[buffer.remaining()]; buffer.get(encrypted);
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE, key(), new GCMParameterSpec(128, iv));
            return new String(cipher.doFinal(encrypted), java.nio.charset.StandardCharsets.UTF_8);
        } catch (Exception e) {
            clearToken(context);
            return "";
        }
    }

    static void clearToken(Context context) {
        context.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit().remove(TOKEN).apply();
    }

    private static SecretKey key() throws Exception {
        KeyStore store = KeyStore.getInstance("AndroidKeyStore"); store.load(null);
        java.security.Key existing = store.getKey(KEY_ALIAS, null);
        if (existing instanceof SecretKey) return (SecretKey) existing;
        KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
        generator.init(new KeyGenParameterSpec.Builder(KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build());
        return generator.generateKey();
    }
}

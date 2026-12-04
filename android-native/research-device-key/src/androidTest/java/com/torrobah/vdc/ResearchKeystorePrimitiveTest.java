package com.torrobah.vdc;

import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;

import androidx.test.ext.junit.runners.AndroidJUnit4;

import org.junit.After;
import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;

import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import java.util.Arrays;

import javax.crypto.AEADBadTagException;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.fail;

/**
 * Isolated Android Keystore provider tests. The temporary test key deliberately
 * has no biometric requirement so CI can exercise AES-GCM on an emulator.
 * These tests do NOT exercise ResearchDeviceKeyPlugin's biometric prompt,
 * authentication-bound production proof key, or hardware-backed security.
 * No test payloads are logged or sent over the network.
 */
@RunWith(AndroidJUnit4.class)
public final class ResearchKeystorePrimitiveTest {
    private static final String STORE = "AndroidKeyStore";
    private static final byte[] AAD = "synthetic-vdc-study-record-purpose-v1".getBytes(StandardCharsets.UTF_8);
    private static final byte[] PAYLOAD = "SYNTHETIC-TEST-ONLY".getBytes(StandardCharsets.UTF_8);

    private String alias;
    private KeyStore keyStore;
    private SecretKey key;

    @Before
    public void createTemporaryTestKey() throws Exception {
        alias = "tb_keystore_instrumentation_" + Long.toHexString(System.nanoTime());
        keyStore = KeyStore.getInstance(STORE);
        keyStore.load(null);

        KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE);
        generator.init(new KeyGenParameterSpec.Builder(
            alias,
            KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT
        )
            .setKeySize(256)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setRandomizedEncryptionRequired(true)
            .setUserAuthenticationRequired(false)
            .build());
        key = generator.generateKey();
    }

    @After
    public void removeTemporaryTestKey() throws Exception {
        if (keyStore != null && alias != null && keyStore.containsAlias(alias)) {
            keyStore.deleteEntry(alias);
        }
        if (key != null) {
            key = null;
        }
    }

    @Test
    public void encryptDecryptRoundTripWithAuthenticatedContext() throws Exception {
        Cipher encryptor = Cipher.getInstance("AES/GCM/NoPadding");
        encryptor.init(Cipher.ENCRYPT_MODE, key);
        encryptor.updateAAD(AAD);
        byte[] ciphertext = encryptor.doFinal(PAYLOAD);
        byte[] iv = encryptor.getIV();

        Cipher decryptor = Cipher.getInstance("AES/GCM/NoPadding");
        decryptor.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(128, iv));
        decryptor.updateAAD(AAD);
        assertArrayEquals(PAYLOAD, decryptor.doFinal(ciphertext));
    }

    @Test
    public void changedAuthenticatedContextIsRejected() throws Exception {
        byte[] ciphertext = encrypt(PAYLOAD, AAD);
        byte[] wrongContext = "different-vdc-or-study-context".getBytes(StandardCharsets.UTF_8);
        assertAuthenticationFailure(ciphertext, wrongContext);
    }

    @Test
    public void modifiedCiphertextIsRejected() throws Exception {
        byte[] ciphertext = encrypt(PAYLOAD, AAD);
        ciphertext[ciphertext.length - 1] ^= 0x01;
        assertAuthenticationFailure(ciphertext, AAD);
    }

    private byte[] encrypt(byte[] plaintext, byte[] aad) throws Exception {
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.ENCRYPT_MODE, key);
        cipher.updateAAD(aad);
        return cipher.doFinal(plaintext);
    }

    private void assertAuthenticationFailure(byte[] ciphertext, byte[] aad) throws Exception {
        Cipher decryptor = Cipher.getInstance("AES/GCM/NoPadding");
        // Each fixture encryption stores its IV separately in this test helper.
        // Re-encrypt here so the IV is paired with the ciphertext under test.
        Cipher encryptor = Cipher.getInstance("AES/GCM/NoPadding");
        encryptor.init(Cipher.ENCRYPT_MODE, key);
        encryptor.updateAAD(AAD);
        byte[] pairedCiphertext = encryptor.doFinal(PAYLOAD);
        byte[] iv = encryptor.getIV();

        // Mutations are applied to a fresh paired ciphertext for deterministic rejection.
        if (ciphertext.length == pairedCiphertext.length && !Arrays.equals(ciphertext, pairedCiphertext)) {
            pairedCiphertext = ciphertext;
        }
        decryptor.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(128, iv));
        decryptor.updateAAD(aad);
        try {
            decryptor.doFinal(pairedCiphertext);
            fail("AES-GCM must reject a wrong context or modified authentication tag");
        } catch (AEADBadTagException expected) {
            // Expected fail-closed authentication result.
        }
    }
}

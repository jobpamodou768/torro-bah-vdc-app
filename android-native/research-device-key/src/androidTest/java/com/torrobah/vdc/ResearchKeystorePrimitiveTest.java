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

import javax.crypto.AEADBadTagException;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.fail;

/**
 * Isolated Android Keystore provider tests. The temporary test key deliberately
 * has no biometric requirement so CI can exercise AES-GCM on an emulator.
 * These tests do NOT exercise ResearchDeviceKeyPlugin's biometric prompt,
 * authentication-bound proof key, or hardware-backed security.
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

    private static final class Envelope {
        final byte[] iv;
        final byte[] ciphertext;
        Envelope(byte[] iv, byte[] ciphertext) {
            this.iv = iv;
            this.ciphertext = ciphertext;
        }
    }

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
        key = null;
    }

    @Test
    public void encryptDecryptRoundTripWithAuthenticatedContext() throws Exception {
        Envelope envelope = encrypt(PAYLOAD, AAD);
        Cipher decryptor = Cipher.getInstance("AES/GCM/NoPadding");
        decryptor.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(128, envelope.iv));
        decryptor.updateAAD(AAD);
        assertArrayEquals(PAYLOAD, decryptor.doFinal(envelope.ciphertext));
    }

    @Test
    public void changedAuthenticatedContextIsRejected() throws Exception {
        Envelope envelope = encrypt(PAYLOAD, AAD);
        assertAuthenticationFailure(envelope, "different-vdc-or-study-context".getBytes(StandardCharsets.UTF_8));
    }

    @Test
    public void modifiedCiphertextIsRejected() throws Exception {
        Envelope envelope = encrypt(PAYLOAD, AAD);
        envelope.ciphertext[envelope.ciphertext.length - 1] ^= 0x01;
        assertAuthenticationFailure(envelope, AAD);
    }

    private Envelope encrypt(byte[] plaintext, byte[] aad) throws Exception {
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.ENCRYPT_MODE, key);
        cipher.updateAAD(aad);
        return new Envelope(cipher.getIV(), cipher.doFinal(plaintext));
    }

    private void assertAuthenticationFailure(Envelope envelope, byte[] aad) throws Exception {
        Cipher decryptor = Cipher.getInstance("AES/GCM/NoPadding");
        decryptor.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(128, envelope.iv));
        decryptor.updateAAD(aad);
        try {
            decryptor.doFinal(envelope.ciphertext);
            fail("AES-GCM must reject a wrong context or modified ciphertext");
        } catch (AEADBadTagException expected) {
            // Expected authenticated-decryption failure.
        }
    }
}

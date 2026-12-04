package com.torrobah.vdc;

import android.os.Build;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyInfo;
import android.security.keystore.KeyProperties;
import android.util.Base64;

import androidx.biometric.BiometricPrompt;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

import java.nio.charset.StandardCharsets;
import java.security.Key;
import java.security.KeyStore;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.security.UnrecoverableKeyException;
import java.security.spec.InvalidKeySpecException;
import java.util.concurrent.Executor;

import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.GCMParameterSpec;

@CapacitorPlugin(name = "ResearchDeviceKey")
public final class ResearchDeviceKeyPlugin extends Plugin {
    private static final String KEYSTORE = "AndroidKeyStore";
    private static final String KEY_ALIAS = "torro_bah_research_poc_v1";
    private static final String TRANSFORMATION = "AES/GCM/NoPadding";
    private static final int IV_BYTES = 12;
    private static final int TAG_BITS = 128;
    private static final int MAX_TEXT_BYTES = 64 * 1024;

    @PluginMethod
    public void createKey(PluginCall call) {
        try {
            KeyStore store = loadStore();
            if (!store.containsAlias(KEY_ALIAS)) {
                KeyGenerator generator = KeyGenerator.getInstance(
                    KeyProperties.KEY_ALGORITHM_AES, KEYSTORE
                );
                KeyGenParameterSpec.Builder spec = new KeyGenParameterSpec.Builder(
                    KEY_ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT
                )
                    .setKeySize(256)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setRandomizedEncryptionRequired(true)
                    .setUserAuthenticationRequired(true)
                    .setInvalidatedByBiometricEnrollment(true);

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    spec.setUserAuthenticationParameters(
                        0, KeyProperties.AUTH_BIOMETRIC_STRONG
                    );
                } else {
                    // Per-operation authentication on older supported Android versions.
                    spec.setUserAuthenticationValidityDurationSeconds(-1);
                }
                generator.init(spec.build());
                generator.generateKey();
            }
            call.resolve(keyStatus());
        } catch (Exception e) {
            call.reject("Could not create the protected device key. No fallback storage is permitted.", "KEY_CREATION_FAILED");
        }
    }

    @PluginMethod
    public void getKeyStatus(PluginCall call) {
        try {
            call.resolve(keyStatus());
        } catch (Exception e) {
            call.reject("Could not inspect the device key.", "KEY_STATUS_FAILED");
        }
    }

    @PluginMethod
    public void encrypt(PluginCall call) {
        String plaintext = call.getString("plaintext");
        String context = canonicalContext(call);
        if (plaintext == null || context == null) {
            call.reject("Plaintext and complete authenticated context are required.", "INVALID_INPUT");
            return;
        }
        byte[] plain = plaintext.getBytes(StandardCharsets.UTF_8);
        if (plain.length == 0 || plain.length > MAX_TEXT_BYTES) {
            call.reject("Synthetic payload must be between 1 byte and 64 KiB.", "INVALID_INPUT");
            return;
        }
        try {
            SecretKey key = getSecretKey();
            Cipher cipher = Cipher.getInstance(TRANSFORMATION);
            cipher.init(Cipher.ENCRYPT_MODE, key);
            cipher.updateAAD(context.getBytes(StandardCharsets.UTF_8));
            authenticateAndRun(call, cipher, plain, true, context);
        } catch (Exception e) {
            call.reject("Protected encryption could not be prepared. Check key status and biometric enrolment.", "ENCRYPT_INIT_FAILED");
        }
    }

    @PluginMethod
    public void decrypt(PluginCall call) {
        String ciphertext = call.getString("ciphertext");
        String ivText = call.getString("iv");
        String context = canonicalContext(call);
        if (ciphertext == null || ivText == null || context == null) {
            call.reject("Ciphertext, IV and complete authenticated context are required.", "INVALID_INPUT");
            return;
        }
        try {
            byte[] encrypted = Base64.decode(ciphertext, Base64.NO_WRAP);
            byte[] iv = Base64.decode(ivText, Base64.NO_WRAP);
            if (iv.length != IV_BYTES || encrypted.length < 16 || encrypted.length > MAX_TEXT_BYTES + 16) {
                call.reject("Invalid encrypted payload envelope.", "INVALID_ENVELOPE");
                return;
            }
            SecretKey key = getSecretKey();
            Cipher cipher = Cipher.getInstance(TRANSFORMATION);
            cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(TAG_BITS, iv));
            cipher.updateAAD(context.getBytes(StandardCharsets.UTF_8));
            authenticateAndRun(call, cipher, encrypted, false, context);
        } catch (Exception e) {
            call.reject("Protected decryption could not be prepared. The key may be absent or invalidated.", "DECRYPT_INIT_FAILED");
        }
    }

    @PluginMethod
    public void deleteKey(PluginCall call) {
        try {
            KeyStore store = loadStore();
            if (store.containsAlias(KEY_ALIAS)) store.deleteEntry(KEY_ALIAS);
            JSObject result = new JSObject();
            result.put("exists", false);
            result.put("warning", "Deleting this proof key makes its ciphertext permanently unreadable.");
            call.resolve(result);
        } catch (Exception e) {
            call.reject("Could not delete the proof key.", "KEY_DELETE_FAILED");
        }
    }

    private void authenticateAndRun(
        PluginCall call, Cipher cipher, byte[] input, boolean encrypt, String context
    ) {
        Executor executor = command -> getActivity().runOnUiThread(command);
        BiometricPrompt prompt = new BiometricPrompt(
            getActivity(),
            executor,
            new BiometricPrompt.AuthenticationCallback() {
                @Override
                public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult result) {
                    super.onAuthenticationSucceeded(result);
                    try {
                        Cipher authorised = result.getCryptoObject().getCipher();
                        byte[] output = authorised.doFinal(input);
                        JSObject response = new JSObject();
                        if (encrypt) {
                            response.put("ciphertext", Base64.encodeToString(output, Base64.NO_WRAP));
                            response.put("iv", Base64.encodeToString(authorised.getIV(), Base64.NO_WRAP));
                            response.put("algorithm", "AES-256-GCM");
                            response.put("formatVersion", 1);
                            response.put("contextSha256", sha256(context));
                        } else {
                            response.put("plaintext", new String(output, StandardCharsets.UTF_8));
                        }
                        call.resolve(response);
                    } catch (Exception e) {
                        call.reject("Authenticated cryptographic operation failed closed.", "CRYPTO_OPERATION_FAILED");
                    }
                }

                @Override
                public void onAuthenticationError(int errorCode, CharSequence errString) {
                    super.onAuthenticationError(errorCode, errString);
                    call.reject("Device authentication was not completed. " + errString, "AUTHENTICATION_FAILED");
                }

                @Override
                public void onAuthenticationFailed() {
                    super.onAuthenticationFailed();
                    // BiometricPrompt remains active; no data is returned.
                }
            }
        );

        BiometricPrompt.PromptInfo.Builder info = new BiometricPrompt.PromptInfo.Builder()
            .setTitle(encrypt ? "Protect synthetic research test data" : "Unlock synthetic research test data")
            .setSubtitle("Authenticate to use this device-held key")
            .setConfirmationRequired(true);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            info.setAllowedAuthenticators(androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG);
        } else {
            info.setNegativeButtonText("Cancel");
        }
        prompt.authenticate(info.build(), new BiometricPrompt.CryptoObject(cipher));
    }

    private JSObject keyStatus() throws Exception {
        KeyStore store = loadStore();
        JSObject result = new JSObject();
        boolean exists = store.containsAlias(KEY_ALIAS);
        result.put("exists", exists);
        result.put("keyAlias", KEY_ALIAS);
        result.put("algorithm", "AES-256-GCM");
        result.put("authenticationRequired", true);
        result.put("authenticationPolicy", "BIOMETRIC_STRONG_PER_OPERATION");
        if (exists) {
            SecretKey key = getSecretKey();
            SecretKeyFactory factory = SecretKeyFactory.getInstance(key.getAlgorithm(), KEYSTORE);
            KeyInfo info = (KeyInfo) factory.getKeySpec(key, KeyInfo.class);
            boolean hardware = info.isInsideSecureHardware();
            result.put("hardwareBacked", hardware);
            result.put("securityLevel", hardware ? "HARDWARE_BACKED_REPORTED" : "SOFTWARE_BACKED_REPORTED");
        } else {
            result.put("hardwareBacked", JSONObjectNull.VALUE);
            result.put("securityLevel", "NOT_CREATED");
        }
        result.put("productionReady", false);
        return result;
    }

    private SecretKey getSecretKey() throws Exception {
        Key key = loadStore().getKey(KEY_ALIAS, null);
        if (!(key instanceof SecretKey)) throw new UnrecoverableKeyException("Device key missing");
        return (SecretKey) key;
    }

    private KeyStore loadStore() throws Exception {
        KeyStore store = KeyStore.getInstance(KEYSTORE);
        store.load(null);
        return store;
    }

    private String canonicalContext(PluginCall call) {
        String[] names = {"vdcId", "studyId", "recordId", "purpose"};
        StringBuilder out = new StringBuilder("formatVersion=1;");
        for (String name : names) {
            String value = call.getString(name);
            if (value == null || value.trim().isEmpty() || value.length() > 256) return null;
            out.append(name).append('=').append(value.length()).append(':').append(value).append(';');
        }
        return out.toString();
    }

    private String sha256(String value) throws NoSuchAlgorithmException {
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8));
        return Base64.encodeToString(digest, Base64.NO_WRAP);
    }

    // JSObject has no JSON-null constant; null is represented by a missing value.
    private static final class JSONObjectNull {
        static final String VALUE = "not_available";
    }
}

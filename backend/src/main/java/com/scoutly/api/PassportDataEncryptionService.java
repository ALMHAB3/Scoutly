package com.scoutly.api;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.PublicKey;
import java.security.SecureRandom;
import java.security.interfaces.RSAPrivateCrtKey;
import java.security.spec.MGF1ParameterSpec;
import java.security.spec.PKCS8EncodedKeySpec;
import java.security.spec.RSAPublicKeySpec;
import java.util.Base64;
import javax.crypto.AEADBadTagException;
import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.OAEPParameterSpec;
import javax.crypto.spec.PSource;
import javax.crypto.spec.SecretKeySpec;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * Hybrid RSA encryption for passport data at rest. Each payload gets a fresh
 * AES-256 key and GCM nonce; RSA-OAEP-SHA256 wraps that data key.
 */
@Component
public class PassportDataEncryptionService {
    private static final int AES_KEY_BITS = 256;
    private static final int NONCE_BYTES = 12;
    private static final int TAG_BITS = 128;
    private static final int MIN_RSA_BITS = 3072;
    private static final OAEPParameterSpec OAEP_SHA256 = new OAEPParameterSpec(
            "SHA-256", "MGF1", MGF1ParameterSpec.SHA256, PSource.PSpecified.DEFAULT);

    private final String privateKeyPem;
    private final SecureRandom random = new SecureRandom();
    private volatile KeyMaterial cachedKeyMaterial;

    public PassportDataEncryptionService(
            @Value("${PASSPORT_RSA_PRIVATE_KEY:}") String privateKeyPem) {
        this.privateKeyPem = privateKeyPem == null ? "" : privateKeyPem.trim();
    }

    public EncryptedValue encrypt(long userId, String field, byte[] plaintext) {
        validateContext(userId, field);
        if (plaintext == null) throw new IllegalArgumentException("Missing plaintext");
        byte[] nonce = new byte[NONCE_BYTES];
        random.nextBytes(nonce);
        byte[] dataKey = new byte[AES_KEY_BITS / 8];
        random.nextBytes(dataKey);
        try {
            Cipher contentCipher = Cipher.getInstance("AES/GCM/NoPadding");
            contentCipher.init(Cipher.ENCRYPT_MODE,
                    new SecretKeySpec(dataKey, "AES"),
                    new GCMParameterSpec(TAG_BITS, nonce));
            contentCipher.updateAAD(associatedData(userId, field));
            byte[] ciphertext = contentCipher.doFinal(plaintext);

            Cipher keyCipher = Cipher.getInstance("RSA/ECB/OAEPWithSHA-256AndMGF1Padding");
            keyCipher.init(Cipher.ENCRYPT_MODE, keyMaterial().publicKey(), OAEP_SHA256);
            byte[] wrappedKey = keyCipher.doFinal(dataKey);
            return new EncryptedValue(wrappedKey, nonce, ciphertext);
        } catch (GeneralSecurityException exception) {
            throw new IllegalStateException("Passport data encryption failed", exception);
        } finally {
            java.util.Arrays.fill(dataKey, (byte) 0);
        }
    }

    public byte[] decrypt(
            long userId, String field, byte[] wrappedKey, byte[] nonce, byte[] ciphertext) {
        validateContext(userId, field);
        if (wrappedKey == null || nonce == null || ciphertext == null) {
            throw new PassportDataIntegrityException();
        }
        try {
            Cipher keyCipher = Cipher.getInstance("RSA/ECB/OAEPWithSHA-256AndMGF1Padding");
            keyCipher.init(Cipher.DECRYPT_MODE, keyMaterial().privateKey(), OAEP_SHA256);
            byte[] dataKey = keyCipher.doFinal(wrappedKey);
            if (dataKey.length != AES_KEY_BITS / 8 || nonce.length != NONCE_BYTES) {
                java.util.Arrays.fill(dataKey, (byte) 0);
                throw new PassportDataIntegrityException();
            }
            try {
                Cipher contentCipher = Cipher.getInstance("AES/GCM/NoPadding");
                contentCipher.init(Cipher.DECRYPT_MODE,
                        new SecretKeySpec(dataKey, "AES"),
                        new GCMParameterSpec(TAG_BITS, nonce));
                contentCipher.updateAAD(associatedData(userId, field));
                return contentCipher.doFinal(ciphertext);
            } finally {
                java.util.Arrays.fill(dataKey, (byte) 0);
            }
        } catch (AEADBadTagException exception) {
            throw new PassportDataIntegrityException();
        } catch (GeneralSecurityException exception) {
            throw new PassportDataIntegrityException();
        }
    }

    private KeyMaterial keyMaterial() {
        KeyMaterial material = cachedKeyMaterial;
        if (material != null) return material;
        synchronized (this) {
            material = cachedKeyMaterial;
            if (material != null) return material;
            try {
                String encoded = privateKeyPem
                        .replace("-----BEGIN PRIVATE KEY-----", "")
                        .replace("-----END PRIVATE KEY-----", "")
                        .replaceAll("\\s", "");
                if (encoded.isBlank()) throw new IllegalArgumentException("Missing RSA key");
                byte[] keyBytes = Base64.getDecoder().decode(encoded);
                var privateKey = KeyFactory.getInstance("RSA")
                        .generatePrivate(new PKCS8EncodedKeySpec(keyBytes));
                if (!(privateKey instanceof RSAPrivateCrtKey rsa)
                        || rsa.getModulus().bitLength() < MIN_RSA_BITS) {
                    throw new IllegalArgumentException("RSA key is too small");
                }
                PublicKey publicKey = KeyFactory.getInstance("RSA").generatePublic(
                        new RSAPublicKeySpec(rsa.getModulus(), rsa.getPublicExponent()));
                material = new KeyMaterial(privateKey, publicKey);
                cachedKeyMaterial = material;
                return material;
            } catch (GeneralSecurityException | IllegalArgumentException exception) {
                throw new EncryptionKeyUnavailableException();
            }
        }
    }

    private static byte[] associatedData(long userId, String field) {
        validateContext(userId, field);
        return ("scoutly:passport:v2:" + userId + ":" + field)
                .getBytes(StandardCharsets.UTF_8);
    }

    private static void validateContext(long userId, String field) {
        if (userId < 1 || field == null || !field.matches("[a-z][a-z0-9-]{0,63}")) {
            throw new IllegalArgumentException("Invalid passport encryption context");
        }
    }

    private record KeyMaterial(java.security.PrivateKey privateKey, PublicKey publicKey) { }

    public record EncryptedValue(byte[] wrappedKey, byte[] nonce, byte[] ciphertext) { }

    public static final class EncryptionKeyUnavailableException extends RuntimeException {
        private EncryptionKeyUnavailableException() {
            super("Passport RSA private key is unavailable or invalid");
        }
    }

    public static final class PassportDataIntegrityException extends RuntimeException {
        private PassportDataIntegrityException() {
            super("Passport data failed its integrity check");
        }
    }
}

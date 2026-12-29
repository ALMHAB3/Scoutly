package com.scoutly.api;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.OAEPParameterSpec;
import javax.crypto.spec.PSource;
import javax.crypto.spec.SecretKeySpec;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.MessageDigest;
import java.security.PrivateKey;
import java.security.PublicKey;
import java.security.SecureRandom;
import java.security.interfaces.RSAPrivateCrtKey;
import java.security.spec.MGF1ParameterSpec;
import java.security.spec.PKCS8EncodedKeySpec;
import java.security.spec.RSAPublicKeySpec;
import java.util.Arrays;
import java.util.Base64;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Seals passport data before it is stored. Every value gets its own AES-256-GCM
 * key, which is wrapped with the server's RSA key (OAEP-SHA256). The owner and
 * the field are authenticated, so a value cannot be moved to another account.
 *
 * <p>Sealed data names its RSA key. To replace the key, move the old one to
 * {@code PASSPORT_RSA_PREVIOUS_KEYS} and reseal; see docs/PASSPORT_ENCRYPTION.md.
 */
@Service
public class PassportDataEncryptionService {
    private static final Logger LOG = LoggerFactory.getLogger(PassportDataEncryptionService.class);
    private static final int MIN_RSA_BITS = 3072;
    private static final int NONCE_BYTES = 12;
    private static final int TAG_BITS = 128;
    private static final String RSA = "RSA/ECB/OAEPWithSHA-256AndMGF1Padding";
    private static final OAEPParameterSpec OAEP_SHA256 = new OAEPParameterSpec(
            "SHA-256", "MGF1", MGF1ParameterSpec.SHA256, PSource.PSpecified.DEFAULT);
    private static final Pattern PEM = Pattern.compile(
            "-----BEGIN PRIVATE KEY-----(.*?)-----END PRIVATE KEY-----", Pattern.DOTALL);

    private final SecureRandom random = new SecureRandom();
    private final Map<String, KeyPair> keys = new LinkedHashMap<>();
    private final String currentKeyId;

    public PassportDataEncryptionService(
            @Value("${scoutly.passport.private-key:}") String privateKey,
            @Value("${scoutly.passport.previous-keys:}") String previousKeys) {
        if (privateKey.isBlank()) {
            if (!previousKeys.isBlank()) {
                throw new IllegalStateException(
                        "PASSPORT_RSA_PREVIOUS_KEYS is set without PASSPORT_RSA_PRIVATE_KEY");
            }
            currentKeyId = null;
            LOG.warn("PASSPORT_RSA_PRIVATE_KEY is not set: passports cannot be added"
                    + " and flight seats cannot be booked");
            return;
        }
        currentKeyId = addKeys(privateKey, "PASSPORT_RSA_PRIVATE_KEY");
        if (keys.size() != 1) {
            throw new IllegalStateException("PASSPORT_RSA_PRIVATE_KEY must hold one key");
        }
        if (!previousKeys.isBlank()) addKeys(previousKeys, "PASSPORT_RSA_PREVIOUS_KEYS");
    }

    /** Sealed bytes and the key that opens them. */
    public record Sealed(String keyId, byte[] data) { }

    /** The same seal as separate columns, the way passport profiles are stored. */
    public record Parts(byte[] wrappedKey, byte[] nonce, byte[] ciphertext) { }

    private record KeyPair(PrivateKey privateKey, PublicKey publicKey) { }

    public boolean available() {
        return currentKeyId != null;
    }

    public void requireAvailable() {
        if (!available()) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE, "PASSPORT_ENCRYPTION_UNAVAILABLE");
        }
    }

    public String currentKeyId() {
        requireAvailable();
        return currentKeyId;
    }

    /** Every key that can still open data, the current one included. */
    public Set<String> knownKeyIds() {
        return Set.copyOf(keys.keySet());
    }

    public Sealed seal(long userId, String field, byte[] plaintext) {
        requireAvailable();
        byte[] dataKey = new byte[32];
        byte[] nonce = new byte[NONCE_BYTES];
        random.nextBytes(dataKey);
        random.nextBytes(nonce);
        try {
            byte[] ciphertext = aes(Cipher.ENCRYPT_MODE, dataKey, nonce, userId, field)
                    .doFinal(plaintext);
            Cipher rsa = Cipher.getInstance(RSA);
            rsa.init(Cipher.ENCRYPT_MODE, keys.get(currentKeyId).publicKey(), OAEP_SHA256);
            byte[] wrapped = rsa.doFinal(dataKey);
            return new Sealed(currentKeyId, join(wrapped, nonce, ciphertext));
        } catch (GeneralSecurityException exception) {
            throw new IllegalStateException("Passport data could not be sealed", exception);
        } finally {
            Arrays.fill(dataKey, (byte) 0);
        }
    }

    public byte[] open(long userId, String field, Sealed sealed) {
        requireAvailable();
        KeyPair key = keys.get(sealed.keyId());
        if (key == null) throw unreadable();
        Parts parts = parts(sealed);
        byte[] dataKey = null;
        try {
            dataKey = unwrap(key, parts.wrappedKey());
            return aes(Cipher.DECRYPT_MODE, dataKey, parts.nonce(), userId, field)
                    .doFinal(parts.ciphertext());
        } catch (GeneralSecurityException | IllegalArgumentException exception) {
            throw unreadable();
        } finally {
            if (dataKey != null) Arrays.fill(dataKey, (byte) 0);
        }
    }

    public static Parts parts(Sealed sealed) {
        try {
            ByteBuffer data = ByteBuffer.wrap(sealed.data());
            byte[] wrapped = new byte[data.getShort()];
            data.get(wrapped);
            byte[] nonce = new byte[NONCE_BYTES];
            data.get(nonce);
            byte[] ciphertext = new byte[data.remaining()];
            data.get(ciphertext);
            return new Parts(wrapped, nonce, ciphertext);
        } catch (java.nio.BufferUnderflowException | NegativeArraySizeException exception) {
            throw unreadable();
        }
    }

    /** Parts stored without the name of their key: the key that unwraps them is looked up. */
    public Sealed fromParts(byte[] wrappedKey, byte[] nonce, byte[] ciphertext) {
        requireAvailable();
        if (wrappedKey == null || nonce == null || nonce.length != NONCE_BYTES
                || ciphertext == null) {
            throw unreadable();
        }
        for (var key : keys.entrySet()) {
            try {
                Arrays.fill(unwrap(key.getValue(), wrappedKey), (byte) 0);
                return new Sealed(key.getKey(), join(wrappedKey, nonce, ciphertext));
            } catch (GeneralSecurityException exception) {
                // Wrapped with another key.
            }
        }
        throw unreadable();
    }

    private static byte[] unwrap(KeyPair key, byte[] wrapped) throws GeneralSecurityException {
        Cipher rsa = Cipher.getInstance(RSA);
        rsa.init(Cipher.DECRYPT_MODE, key.privateKey(), OAEP_SHA256);
        return rsa.doFinal(wrapped);
    }

    private static byte[] join(byte[] wrapped, byte[] nonce, byte[] ciphertext) {
        return ByteBuffer
                .allocate(Short.BYTES + wrapped.length + nonce.length + ciphertext.length)
                .putShort((short) wrapped.length).put(wrapped).put(nonce).put(ciphertext)
                .array();
    }

    private static Cipher aes(int mode, byte[] key, byte[] nonce, long userId, String field)
            throws GeneralSecurityException {
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(mode, new SecretKeySpec(key, "AES"), new GCMParameterSpec(TAG_BITS, nonce));
        cipher.updateAAD(("scoutly:passport:v2:" + userId + ":" + field)
                .getBytes(StandardCharsets.UTF_8));
        return cipher;
    }

    private static ResponseStatusException unreadable() {
        return new ResponseStatusException(
                HttpStatus.INTERNAL_SERVER_ERROR, "PASSPORT_DATA_UNREADABLE");
    }

    /** Adds every key in the setting and returns the last one's id. */
    private String addKeys(String pem, String setting) {
        // Secret stores often keep line breaks as the two characters \n.
        Matcher matcher = PEM.matcher(pem.replace("\\n", "\n"));
        String id = null;
        while (matcher.find()) {
            try {
                KeyFactory factory = KeyFactory.getInstance("RSA");
                RSAPrivateCrtKey key = (RSAPrivateCrtKey) factory.generatePrivate(
                        new PKCS8EncodedKeySpec(Base64.getMimeDecoder().decode(matcher.group(1))));
                if (key.getModulus().bitLength() < MIN_RSA_BITS) {
                    throw new IllegalStateException(
                            setting + " needs an RSA key of at least " + MIN_RSA_BITS + " bits");
                }
                PublicKey publicKey = factory.generatePublic(
                        new RSAPublicKeySpec(key.getModulus(), key.getPublicExponent()));
                id = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                        .digest(publicKey.getEncoded()), 0, 8);
                keys.put(id, new KeyPair(key, publicKey));
            } catch (GeneralSecurityException | IllegalArgumentException
                     | ClassCastException exception) {
                // The cause is left out: it may quote the key.
                throw new IllegalStateException(setting + " is not a valid RSA private key");
            }
        }
        if (id == null) {
            throw new IllegalStateException(
                    setting + " must be an unencrypted PKCS#8 PEM (BEGIN PRIVATE KEY)");
        }
        return id;
    }
}

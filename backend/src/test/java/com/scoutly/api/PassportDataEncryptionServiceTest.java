package com.scoutly.api;

import com.scoutly.api.PassportDataEncryptionService.Sealed;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import java.nio.charset.StandardCharsets;
import java.security.KeyPairGenerator;
import java.util.Base64;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PassportDataEncryptionServiceTest {
    private static final String KEY = newKey(3072);
    private static final byte[] SECRET = "YA1234567".getBytes(StandardCharsets.UTF_8);

    static String newKey(int bits) {
        try {
            KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
            generator.initialize(bits);
            return "-----BEGIN PRIVATE KEY-----\n"
                    + Base64.getMimeEncoder().encodeToString(
                            generator.generateKeyPair().getPrivate().getEncoded())
                    + "\n-----END PRIVATE KEY-----\n";
        } catch (java.security.NoSuchAlgorithmException exception) {
            throw new IllegalStateException(exception);
        }
    }

    private static PassportDataEncryptionService service(String key, String previous) {
        return new PassportDataEncryptionService(key, previous);
    }

    @Test
    void opensWhatItSealedAndNeverStoresItReadable() {
        var service = service(KEY, "");
        Sealed sealed = service.seal(7, "request", SECRET);
        assertArrayEquals(SECRET, service.open(7, "request", sealed));
        assertFalse(new String(sealed.data(), StandardCharsets.ISO_8859_1).contains("YA1234567"));
        assertFalse(java.util.Arrays.equals(
                sealed.data(), service.seal(7, "request", SECRET).data()));
    }

    @Test
    void refusesDataOfAnotherUserAnotherFieldOrChangedData() {
        var service = service(KEY, "");
        Sealed sealed = service.seal(7, "request", SECRET);
        assertUnreadable(() -> service.open(8, "request", sealed));
        assertUnreadable(() -> service.open(7, "photo", sealed));
        byte[] changed = sealed.data().clone();
        changed[changed.length - 1] ^= 1;
        assertUnreadable(() -> service.open(7, "request", new Sealed(sealed.keyId(), changed)));
        assertUnreadable(() -> service.open(
                7, "request", new Sealed(sealed.keyId(), new byte[] {1, 2, 3})));
    }

    @Test
    void acceptsAKeyLargerThanTheMinimum() {
        var service = service(newKey(4096), "");
        assertArrayEquals(SECRET, service.open(7, "request", service.seal(7, "request", SECRET)));
    }

    /** Data written before the seal named its key; the format is spelled out on purpose. */
    @Test
    void opensSeparatePartsWithoutAKeyNameWithAnyKnownKey() throws Exception {
        var pkcs8 = Base64.getMimeDecoder().decode(KEY.replaceAll("-----[A-Z ]+-----", ""));
        var factory = java.security.KeyFactory.getInstance("RSA");
        var rsa = (java.security.interfaces.RSAPrivateCrtKey) factory.generatePrivate(
                new java.security.spec.PKCS8EncodedKeySpec(pkcs8));
        byte[] dataKey = new byte[32];
        byte[] nonce = new byte[12];
        new java.security.SecureRandom().nextBytes(dataKey);
        var aes = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding");
        aes.init(javax.crypto.Cipher.ENCRYPT_MODE,
                new javax.crypto.spec.SecretKeySpec(dataKey, "AES"),
                new javax.crypto.spec.GCMParameterSpec(128, nonce));
        aes.updateAAD("scoutly:passport:v2:7:profile".getBytes(StandardCharsets.UTF_8));
        byte[] ciphertext = aes.doFinal(SECRET);
        var wrap = javax.crypto.Cipher.getInstance("RSA/ECB/OAEPWithSHA-256AndMGF1Padding");
        wrap.init(javax.crypto.Cipher.ENCRYPT_MODE, factory.generatePublic(
                new java.security.spec.RSAPublicKeySpec(rsa.getModulus(), rsa.getPublicExponent())),
                new javax.crypto.spec.OAEPParameterSpec("SHA-256", "MGF1",
                        java.security.spec.MGF1ParameterSpec.SHA256,
                        javax.crypto.spec.PSource.PSpecified.DEFAULT));
        byte[] wrapped = wrap.doFinal(dataKey);

        for (var service : java.util.List.of(service(KEY, ""), service(newKey(3072), KEY))) {
            assertArrayEquals(SECRET,
                    service.open(7, "profile", service.fromParts(wrapped, nonce, ciphertext)));
        }
        assertUnreadable(() -> service(newKey(3072), "").fromParts(wrapped, nonce, ciphertext));
        assertUnreadable(() -> service(KEY, "").fromParts(null, nonce, ciphertext));
        var sealed = service(KEY, "").seal(7, "profile", SECRET);
        var parts = PassportDataEncryptionService.parts(sealed);
        assertArrayEquals(sealed.data(), service(KEY, "").fromParts(
                parts.wrappedKey(), parts.nonce(), parts.ciphertext()).data());
    }

    @Test
    void readsOldDataAfterTheKeyWasReplaced() {
        Sealed old = service(KEY, "").seal(7, "request", SECRET);
        String secondOld = newKey(3072);
        Sealed older = service(secondOld, "").seal(7, "request", SECRET);
        String next = newKey(3072);

        var rotated = service(next, KEY + secondOld);
        assertArrayEquals(SECRET, rotated.open(7, "request", old));
        assertArrayEquals(SECRET, rotated.open(7, "request", older));
        assertNotEquals(old.keyId(), rotated.seal(7, "request", SECRET).keyId());
        assertEquals(3, rotated.knownKeyIds().size());

        assertUnreadable(() -> service(next, "").open(7, "request", old));
    }

    @Test
    void acceptsAKeyPastedOnOneLine() {
        var service = service(KEY.replace("\r", "").replace("\n", "\\n"), "");
        assertEquals(service(KEY, "").currentKeyId(), service.currentKeyId());
    }

    @Test
    void refusesToStoreAnythingWithoutAKey() {
        var service = service(" ", "");
        assertFalse(service.available());
        var failure = assertThrows(ResponseStatusException.class,
                () -> service.seal(7, "request", SECRET));
        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, failure.getStatusCode());
        assertTrue(service(KEY, "").available());
    }

    @Test
    void refusesToStartWithAWeakOrBrokenKeyWithoutRevealingIt() {
        assertThrows(IllegalStateException.class, () -> service(newKey(2048), ""));
        var failure = assertThrows(IllegalStateException.class, () -> service("not-a-key", ""));
        assertFalse(failure.toString().contains("not-a-key"));
        assertThrows(IllegalStateException.class, () -> service("", KEY));
    }

    private static void assertUnreadable(org.junit.jupiter.api.function.Executable read) {
        var failure = assertThrows(ResponseStatusException.class, read);
        assertEquals("PASSPORT_DATA_UNREADABLE", failure.getReason());
    }
}

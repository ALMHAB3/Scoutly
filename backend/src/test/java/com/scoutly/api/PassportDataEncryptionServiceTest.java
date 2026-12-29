package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.*;

import java.nio.charset.StandardCharsets;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.util.Base64;

import org.junit.jupiter.api.Test;

class PassportDataEncryptionServiceTest {
    static final KeyPair TEST_KEY = generateKeyPair(3072);
    private static final KeyPair WEAK_KEY = generateKeyPair(2048);

    @Test
    void hybridEncryptsAndDecryptsWithUniqueDataKeysAndNonces() {
        PassportDataEncryptionService encryption =
                new PassportDataEncryptionService(privateKeyPem(TEST_KEY));
        byte[] plaintext = "AB1234567".getBytes(StandardCharsets.UTF_8);

        var first = encryption.encrypt(7, "profile", plaintext);
        var second = encryption.encrypt(7, "profile", plaintext);

        assertEquals(384, first.wrappedKey().length);
        assertEquals(12, first.nonce().length);
        assertFalse(java.util.Arrays.equals(first.wrappedKey(), second.wrappedKey()));
        assertFalse(java.util.Arrays.equals(first.nonce(), second.nonce()));
        assertFalse(java.util.Arrays.equals(plaintext, first.ciphertext()));
        assertArrayEquals(plaintext,
                encryption.decrypt(
                        7, "profile", first.wrappedKey(), first.nonce(), first.ciphertext()));
    }

    @Test
    void ciphertextCannotBeMovedToAnotherUserOrField() {
        PassportDataEncryptionService encryption =
                new PassportDataEncryptionService(privateKeyPem(TEST_KEY));
        var encrypted = encryption.encrypt(
                7, "passport-image", new byte[] {1, 2, 3, 4});

        assertThrows(
                PassportDataEncryptionService.PassportDataIntegrityException.class,
                () -> encryption.decrypt(
                        8, "passport-image", encrypted.wrappedKey(),
                        encrypted.nonce(), encrypted.ciphertext()));
        assertThrows(
                PassportDataEncryptionService.PassportDataIntegrityException.class,
                () -> encryption.decrypt(
                        7, "number", encrypted.wrappedKey(),
                        encrypted.nonce(), encrypted.ciphertext()));
    }

    @Test
    void missingInvalidOrWeakPrivateKeysFailClosed() {
        PassportDataEncryptionService missing =
                new PassportDataEncryptionService("");
        PassportDataEncryptionService invalid =
                new PassportDataEncryptionService("not a PEM key");
        PassportDataEncryptionService weak =
                new PassportDataEncryptionService(privateKeyPem(WEAK_KEY));

        assertThrows(
                PassportDataEncryptionService.EncryptionKeyUnavailableException.class,
                () -> missing.encrypt(7, "profile", new byte[] {1}));
        assertThrows(
                PassportDataEncryptionService.EncryptionKeyUnavailableException.class,
                () -> invalid.encrypt(7, "profile", new byte[] {1}));
        assertThrows(
                PassportDataEncryptionService.EncryptionKeyUnavailableException.class,
                () -> weak.encrypt(7, "profile", new byte[] {1}));
    }

    private static KeyPair generateKeyPair(int bits) {
        try {
            KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
            generator.initialize(bits);
            return generator.generateKeyPair();
        } catch (java.security.GeneralSecurityException exception) {
            throw new ExceptionInInitializerError(exception);
        }
    }

    static String privateKeyPem(KeyPair keyPair) {
        String encoded = Base64.getMimeEncoder(64, new byte[] {'\n'})
                .encodeToString(keyPair.getPrivate().getEncoded());
        return "-----BEGIN PRIVATE KEY-----\n" + encoded + "\n-----END PRIVATE KEY-----";
    }
}

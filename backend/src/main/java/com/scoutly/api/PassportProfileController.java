package com.scoutly.api;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

/** RSA-wrapped, hybrid-encrypted passport data scoped to the authenticated owner. */
@RestController
@RequestMapping("/api/profile/passport")
public class PassportProfileController {
    private static final Pattern PASSPORT_NUMBER = Pattern.compile("[A-Z0-9]{5,20}");
    private static final Pattern COUNTRY_CODE = Pattern.compile("[A-Z]{2}");
    private static final Pattern NAME = Pattern.compile("^[\\p{L}][\\p{L} .'-]{0,119}$");
    private static final Pattern NATIONALITY =
            Pattern.compile("^[\\p{L}][\\p{L} .'-]{1,59}$");
    private static final Set<String> GENDERS = Set.of("M", "F", "X");
    private static final long MAX_IMAGE_BYTES = 5L * 1024 * 1024;
    private static final String PROFILE_FIELD = "profile";
    private static final String IMAGE_FIELD = "profile-image";

    private static final ObjectMapper JSON = new ObjectMapper();

    private final JdbcTemplate jdbc;
    private final PassportDataEncryptionService encryption;

    public PassportProfileController(
            JdbcTemplate jdbc, PassportDataEncryptionService encryption) {
        this.jdbc = jdbc;
        this.encryption = encryption;
    }

    @GetMapping
    @Transactional
    public ResponseEntity<Map<String, Object>> get(HttpServletRequest request) {
        long userId = requireUserId(request);
        requireInstalled();
        List<StoredProfile> rows = jdbc.query("""
                SELECT profile_key_envelope, profile_nonce, profile_ciphertext,
                       image_ciphertext
                FROM public.user_passport_profiles WHERE user_id = ?
                """, (RowMapper<StoredProfile>) (row, index) -> new StoredProfile(
                row.getBytes("profile_key_envelope"),
                row.getBytes("profile_nonce"),
                row.getBytes("profile_ciphertext"),
                row.getBytes("image_ciphertext") != null), userId);
        if (rows.isEmpty()) {
            return privateResponse(emptyProfile());
        }

        StoredProfile stored = rows.getFirst();
        byte[] plaintext = decrypt(
                userId, PROFILE_FIELD, stored.keyEnvelope(), stored.nonce(), stored.ciphertext());
        try {
            Map<String, Object> result = new LinkedHashMap<>(
                    JSON.readValue(plaintext, new TypeReference<Map<String, Object>>() { }));
            result.put("has_image", stored.hasImage());
            return privateResponse(result);
        } catch (IOException exception) {
            throw new ResponseStatusException(
                    HttpStatus.INTERNAL_SERVER_ERROR, "PASSPORT_DATA_UNAVAILABLE");
        } finally {
            java.util.Arrays.fill(plaintext, (byte) 0);
        }
    }

    @GetMapping("/image")
    @Transactional
    public ResponseEntity<byte[]> image(HttpServletRequest request) {
        long userId = requireUserId(request);
        requireInstalled();
        List<StoredImage> rows = jdbc.query("""
                SELECT image_key_envelope, image_nonce, image_ciphertext,
                       passport_image_content_type
                FROM public.user_passport_profiles
                WHERE user_id = ? AND image_ciphertext IS NOT NULL
                """, (RowMapper<StoredImage>) (row, index) -> new StoredImage(
                row.getBytes("image_key_envelope"),
                row.getBytes("image_nonce"),
                row.getBytes("image_ciphertext"),
                row.getString("passport_image_content_type")), userId);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Passport image not found");
        }
        StoredImage image = rows.getFirst();
        byte[] content = decrypt(
                userId, IMAGE_FIELD, image.keyEnvelope(), image.nonce(), image.ciphertext());
        return ResponseEntity.ok()
                .cacheControl(CacheControl.noStore())
                .header(HttpHeaders.PRAGMA, "no-cache")
                .contentType(MediaType.parseMediaType(image.contentType()))
                .body(content);
    }

    @PutMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @Transactional
    public ResponseEntity<Map<String, Object>> save(
            @RequestParam("full_name") String fullName,
            @RequestParam("date_of_birth") String dateOfBirth,
            @RequestParam("gender") String gender,
            @RequestParam("nationality") String nationality,
            @RequestParam("passport_number") String passportNumber,
            @RequestParam("passport_issuing_country") String issuingCountry,
            @RequestParam("passport_expiry") String passportExpiry,
            @RequestParam(value = "passport_image", required = false) MultipartFile photo,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        requireInstalled();

        Map<String, String> profile = validatedProfile(
                fullName, dateOfBirth, gender, nationality, passportNumber,
                issuingCountry, passportExpiry);
        byte[] photoBytes = null;
        String contentType = null;
        if (photo != null && !photo.isEmpty()) {
            if (photo.getSize() > MAX_IMAGE_BYTES) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "PASSPORT_IMAGE_TOO_LARGE");
            }
            try {
                photoBytes = photo.getBytes();
            } catch (IOException exception) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "PASSPORT_IMAGE_INVALID");
            }
            if (photoBytes.length == 0 || photoBytes.length > MAX_IMAGE_BYTES) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "PASSPORT_IMAGE_TOO_LARGE");
            }
            contentType = ProfilePhotoStorage.imageType(photoBytes);
            if (contentType == null) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "PASSPORT_IMAGE_INVALID");
            }
        }

        byte[] profilePlaintext;
        try {
            profilePlaintext = JSON.writeValueAsBytes(profile);
        } catch (IOException exception) {
            throw new IllegalStateException("Could not encode passport profile", exception);
        }
        PassportDataEncryptionService.EncryptedValue encryptedProfile =
                encrypt(userId, PROFILE_FIELD, profilePlaintext);
        java.util.Arrays.fill(profilePlaintext, (byte) 0);

        if (photoBytes == null) {
            jdbc.update("""
                    INSERT INTO public.user_passport_profiles (
                        user_id, profile_key_envelope, profile_nonce, profile_ciphertext
                    ) VALUES (?, ?, ?, ?)
                    ON CONFLICT (user_id) DO UPDATE SET
                        profile_key_envelope = EXCLUDED.profile_key_envelope,
                        profile_nonce = EXCLUDED.profile_nonce,
                        profile_ciphertext = EXCLUDED.profile_ciphertext,
                        updated_at = NOW()
                    """, userId, encryptedProfile.wrappedKey(),
                    encryptedProfile.nonce(), encryptedProfile.ciphertext());
        } else {
            PassportDataEncryptionService.EncryptedValue encryptedImage =
                    encrypt(userId, IMAGE_FIELD, photoBytes);
            java.util.Arrays.fill(photoBytes, (byte) 0);
            jdbc.update("""
                    INSERT INTO public.user_passport_profiles (
                        user_id, profile_key_envelope, profile_nonce, profile_ciphertext,
                        image_key_envelope, image_nonce, image_ciphertext,
                        passport_image_content_type
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT (user_id) DO UPDATE SET
                        profile_key_envelope = EXCLUDED.profile_key_envelope,
                        profile_nonce = EXCLUDED.profile_nonce,
                        profile_ciphertext = EXCLUDED.profile_ciphertext,
                        image_key_envelope = EXCLUDED.image_key_envelope,
                        image_nonce = EXCLUDED.image_nonce,
                        image_ciphertext = EXCLUDED.image_ciphertext,
                        passport_image_content_type = EXCLUDED.passport_image_content_type,
                        updated_at = NOW()
                    """, userId, encryptedProfile.wrappedKey(),
                    encryptedProfile.nonce(), encryptedProfile.ciphertext(),
                    encryptedImage.wrappedKey(), encryptedImage.nonce(),
                    encryptedImage.ciphertext(), contentType);
        }
        boolean hasImage = Boolean.TRUE.equals(jdbc.queryForObject("""
                SELECT image_ciphertext IS NOT NULL
                FROM public.user_passport_profiles WHERE user_id = ?
                """, Boolean.class, userId));
        return privateResponse(Map.of("saved", true, "has_image", hasImage));
    }

    @DeleteMapping
    @Transactional
    public ResponseEntity<Void> delete(HttpServletRequest request) {
        long userId = requireUserId(request);
        requireInstalled();
        jdbc.update("DELETE FROM public.user_passport_profiles WHERE user_id = ?", userId);
        return ResponseEntity.noContent().cacheControl(CacheControl.noStore()).build();
    }

    private PassportDataEncryptionService.EncryptedValue encrypt(
            long userId, String field, byte[] plaintext) {
        try {
            return encryption.encrypt(userId, field, plaintext);
        } catch (PassportDataEncryptionService.EncryptionKeyUnavailableException exception) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE, "PASSPORT_ENCRYPTION_UNAVAILABLE");
        }
    }

    private byte[] decrypt(
            long userId, String field, byte[] keyEnvelope, byte[] nonce, byte[] ciphertext) {
        try {
            return encryption.decrypt(userId, field, keyEnvelope, nonce, ciphertext);
        } catch (PassportDataEncryptionService.EncryptionKeyUnavailableException exception) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE, "PASSPORT_ENCRYPTION_UNAVAILABLE");
        } catch (PassportDataEncryptionService.PassportDataIntegrityException exception) {
            throw new ResponseStatusException(
                    HttpStatus.INTERNAL_SERVER_ERROR, "PASSPORT_DATA_UNAVAILABLE");
        }
    }

    private static Map<String, String> validatedProfile(
            String rawName, String rawDob, String rawGender, String rawNationality,
            String rawPassport, String rawIssuingCountry, String rawExpiry) {
        String name = clean(rawName);
        String dob = clean(rawDob);
        String gender = clean(rawGender).toUpperCase(Locale.ROOT);
        String nationality = clean(rawNationality);
        String passport = clean(rawPassport).toUpperCase(Locale.ROOT);
        String issuingCountry = clean(rawIssuingCountry).toUpperCase(Locale.ROOT);
        String expiry = clean(rawExpiry);

        if (!NAME.matcher(name).matches()
                || !validDate(dob, true)
                || !GENDERS.contains(gender)
                || !NATIONALITY.matcher(nationality).matches()
                || !PASSPORT_NUMBER.matcher(passport).matches()
                || !COUNTRY_CODE.matcher(issuingCountry).matches()
                || !validDate(expiry, false)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "PASSPORT_PROFILE_INVALID");
        }
        Map<String, String> profile = new LinkedHashMap<>();
        profile.put("full_name", name);
        profile.put("date_of_birth", dob);
        profile.put("gender", gender);
        profile.put("nationality", nationality);
        profile.put("passport_number", passport);
        profile.put("passport_issuing_country", issuingCountry);
        profile.put("passport_expiry", expiry);
        return profile;
    }

    private static String clean(String value) {
        return value == null ? "" : value.trim();
    }

    private static boolean validDate(String value, boolean birthDate) {
        try {
            LocalDate date = LocalDate.parse(value);
            return birthDate ? !date.isAfter(LocalDate.now()) : date.isAfter(LocalDate.now());
        } catch (DateTimeParseException exception) {
            return false;
        }
    }

    private static Map<String, Object> emptyProfile() {
        Map<String, Object> profile = new LinkedHashMap<>();
        profile.put("full_name", "");
        profile.put("date_of_birth", "");
        profile.put("gender", "");
        profile.put("nationality", "");
        profile.put("passport_number", "");
        profile.put("passport_issuing_country", "");
        profile.put("passport_expiry", "");
        profile.put("has_image", false);
        return profile;
    }

    private void requireInstalled() {
        if (!Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT to_regclass('public.user_passport_profiles') IS NOT NULL",
                Boolean.class))) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE, "PASSPORT_STORAGE_UNAVAILABLE");
        }
    }

    private static long requireUserId(HttpServletRequest request) {
        Object userId = request.getAttribute("authUserId");
        if (!(userId instanceof Number number) || number.longValue() < 1) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unauthenticated");
        }
        return number.longValue();
    }

    private static <T> ResponseEntity<T> privateResponse(T body) {
        return ResponseEntity.ok()
                .cacheControl(CacheControl.noStore())
                .header(HttpHeaders.PRAGMA, "no-cache")
                .body(body);
    }

    private record StoredProfile(
            byte[] keyEnvelope, byte[] nonce, byte[] ciphertext, boolean hasImage) { }

    private record StoredImage(
            byte[] keyEnvelope, byte[] nonce, byte[] ciphertext, String contentType) { }
}

package com.scoutly.api;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.dao.DataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionException;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

/**
 * Account photos and partners' hotel and car photos, kept in the database:
 * files beside the server are lost when it is deployed again. Until migration
 * 20261227_uploaded_images is applied they are still written to the disk.
 */
@Component
public class ProfilePhotoStorage {
    static final String FILE_NAME = "[0-9a-f-]{36}\\.(?:jpg|png|webp)";

    private static final Logger LOG = LoggerFactory.getLogger(ProfilePhotoStorage.class);
    private static final String URL_PREFIX = "/uploads/";
    private static final long MAX_SIZE_BYTES = 5 * 1024 * 1024;
    private static final Map<String, String> EXTENSIONS = Map.of(
            "image/jpeg", ".jpg", "image/png", ".png", "image/webp", ".webp");

    record StoredImage(String contentType, byte[] content) { }

    private final Path uploadDirectory;
    private final JdbcTemplate jdbc;
    private final TransactionTemplate transaction;
    private volatile boolean installed;

    public ProfilePhotoStorage(
            @Value("${app.upload-dir:uploads}") String uploadDirectory,
            JdbcTemplate jdbc,
            ObjectProvider<PlatformTransactionManager> transactionManagers) {
        this.uploadDirectory = Path.of(uploadDirectory).toAbsolutePath().normalize();
        this.jdbc = jdbc;
        PlatformTransactionManager manager = transactionManagers.getIfAvailable();
        this.transaction = manager == null ? null : new TransactionTemplate(manager);
    }

    /** Saves the picture as part of the caller's transaction; returns its path. */
    public String store(MultipartFile photo) {
        if (photo == null || photo.isEmpty()) return null;
        if (photo.getSize() > MAX_SIZE_BYTES) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, "Image must be 5 MB or smaller");
        }
        try {
            byte[] content = photo.getBytes();
            String type = imageType(content);
            if (type == null) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "Image must be JPEG, PNG, or WebP");
            }
            String name = UUID.randomUUID() + EXTENSIONS.get(type);
            if (installed()) {
                insert(name, type, content);
            } else {
                LOG.warn("uploaded_images is missing; an image was saved to the disk instead");
                Files.createDirectories(uploadDirectory);
                Files.write(uploadDirectory.resolve(name), content);
            }
            return URL_PREFIX + name;
        } catch (IOException exception) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Unable to store image");
        }
    }

    /** The picture with this file name, or null. */
    StoredImage load(String name) throws IOException {
        if (!name.matches(FILE_NAME)) return null;
        // Read outside /api, where no request transaction sets the role.
        List<StoredImage> rows = transaction == null ? List.of() : transaction.execute(status -> {
            jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
            return installed() ? jdbc.query(
                    "SELECT content_type, content FROM uploaded_images WHERE file_name = ?",
                    (row, index) -> new StoredImage(row.getString(1), row.getBytes(2)), name)
                    : List.<StoredImage>of();
        });
        if (rows != null && !rows.isEmpty()) return rows.getFirst();
        // Saved on the disk before the pictures moved to the database.
        Path file = uploadDirectory.resolve(name);
        if (!Files.isRegularFile(file)) return null;
        byte[] content = Files.readAllBytes(file);
        String type = imageType(content);
        return type == null ? null : new StoredImage(type, content);
    }

    /** Removes the signed-in user's current photo, before a new one replaces it. */
    void deleteReplaced(String url) {
        if (url == null || !url.matches(URL_PREFIX + FILE_NAME) || !installed()) return;
        String name = url.substring(URL_PREFIX.length());
        if (jdbc.update("DELETE FROM uploaded_images WHERE file_name = ?", name) == 0) return;
        try {
            Files.deleteIfExists(uploadDirectory.resolve(name));
        } catch (IOException exception) {
            LOG.warn("A replaced photo could not be removed from the disk");
        }
    }

    /** Copies pictures saved on the disk earlier; their links stay the same. */
    @EventListener(ApplicationReadyEvent.class)
    public void copyFilesToDatabase() {
        if (transaction == null || jdbc.getDataSource() == null
                || !Files.isDirectory(uploadDirectory)) return;
        int copied = 0;
        int skipped = 0;
        try (DirectoryStream<Path> files = Files.newDirectoryStream(uploadDirectory)) {
            if (!installed()) return;
            Set<String> stored = transaction.execute(status -> {
                jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
                return new HashSet<>(jdbc.queryForList(
                        "SELECT file_name FROM uploaded_images", String.class));
            });
            for (Path file : files) {
                String name = file.getFileName().toString();
                if (!name.matches(FILE_NAME) || stored.contains(name)) continue;
                byte[] content = Files.size(file) > MAX_SIZE_BYTES
                        ? new byte[0] : Files.readAllBytes(file);
                String type = imageType(content);
                if (type == null) {
                    skipped++;
                    continue;
                }
                transaction.executeWithoutResult(status -> {
                    jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
                    insert(name, type, content);
                });
                copied++;
            }
        } catch (IOException | DataAccessException | TransactionException exception) {
            LOG.warn("Copying uploaded images to the database stopped; "
                    + "it is tried again at the next start", exception);
        }
        if (copied + skipped > 0) {
            LOG.info("Copied {} uploaded images to the database; {} were not valid images",
                    copied, skipped);
        }
    }

    /** Read from the file's first bytes, not from what the sender claims. */
    static String imageType(byte[] content) {
        String head = new String(content, 0, Math.min(content.length, 12), StandardCharsets.ISO_8859_1);
        if (head.startsWith("\u00ff\u00d8\u00ff")) return "image/jpeg";
        if (head.startsWith("\u0089PNG\r\n\u001a\n")) return "image/png";
        if (head.startsWith("RIFF") && head.startsWith("WEBP", 8)) return "image/webp";
        return null;
    }

    private void insert(String name, String type, byte[] content) {
        jdbc.update("""
                INSERT INTO uploaded_images (file_name, content_type, content) VALUES (?, ?, ?)
                ON CONFLICT (file_name) DO NOTHING
                """, name, type, content);
    }

    /** Asked first: a failed query would abort the request's transaction. */
    private boolean installed() {
        if (!installed) {
            installed = Boolean.TRUE.equals(jdbc.queryForObject(
                    "SELECT to_regclass('public.uploaded_images') IS NOT NULL", Boolean.class));
        }
        return installed;
    }
}

package com.scoutly.api;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.Locale;
import java.util.UUID;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

/**
 * Stores Ministry-issued visa approval documents (PDF or image) uploaded by
 * administrators under {@code uploads/visa-approvals/}.
 */
@Component
public class VisaDocumentStorage {
    private static final long MAX_SIZE_BYTES = 5 * 1024 * 1024;

    public record StoredDocument(String url, String originalName) {}

    private final Path visaUploadsDirectory;

    public VisaDocumentStorage(@Value("${app.upload-dir:uploads}") String uploadDirectory) {
        this.visaUploadsDirectory = Path.of(uploadDirectory)
                .toAbsolutePath()
                .normalize()
                .resolve("visa-approvals");
    }

    public StoredDocument store(MultipartFile document) {
        if (document == null || document.isEmpty()) return null;
        if (document.getSize() > MAX_SIZE_BYTES) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY,
                    "Approval document must be 5 MB or smaller");
        }

        String extension = extensionFor(document);
        String filename = UUID.randomUUID() + extension;
        String safeOriginalName = sanitizeOriginalName(document.getOriginalFilename(), extension);

        try (InputStream input = document.getInputStream()) {
            Files.createDirectories(visaUploadsDirectory);
            Files.copy(input, visaUploadsDirectory.resolve(filename), StandardCopyOption.REPLACE_EXISTING);
            return new StoredDocument("/uploads/visa-approvals/" + filename, safeOriginalName);
        } catch (IOException exception) {
            throw new ResponseStatusException(
                    HttpStatus.INTERNAL_SERVER_ERROR,
                    "Unable to store visa approval document");
        }
    }

    private static String extensionFor(MultipartFile document) {
        String contentType = String.valueOf(document.getContentType()).toLowerCase(Locale.ROOT);
        String original = document.getOriginalFilename() == null
                ? ""
                : document.getOriginalFilename().toLowerCase(Locale.ROOT);
        return switch (contentType) {
            case "application/pdf" -> ".pdf";
            case "image/jpeg", "image/jpg" -> ".jpg";
            case "image/png" -> ".png";
            case "image/webp" -> ".webp";
            default -> {
                if (original.endsWith(".pdf")) yield ".pdf";
                if (original.endsWith(".jpg") || original.endsWith(".jpeg")) yield ".jpg";
                if (original.endsWith(".png")) yield ".png";
                if (original.endsWith(".webp")) yield ".webp";
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY,
                        "Approval document must be a PDF, JPEG, PNG, or WebP file");
            }
        };
    }

    private static String sanitizeOriginalName(String raw, String extension) {
        String name = raw == null ? "" : raw.trim().replace('\\', '/');
        int slash = name.lastIndexOf('/');
        if (slash >= 0) name = name.substring(slash + 1);
        name = name.replaceAll("[\\r\\n\\t]", "").trim();
        if (name.isEmpty()) return "visa-approval" + extension;
        return name.length() > 255 ? name.substring(0, 255) : name;
    }
}

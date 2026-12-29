package com.scoutly.api;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.regex.Pattern;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

/**
 * Checks the Ministry's visa approval documents (PDF or image) before
 * {@link VisaController} seals them into the database, and reads those that
 * were files under {@code uploads/visa-approvals/} before that.
 */
@Component
public class VisaDocumentStorage {
    private static final long MAX_SIZE_BYTES = 5 * 1024 * 1024;
    private static final String FILE_URL = "/uploads/visa-approvals/";
    private static final Pattern FILE_NAME = Pattern.compile("[0-9a-f-]{36}\\.[a-z]{3,4}");

    public record Document(byte[] content, String name) { }

    private final Path earlierFiles;

    public VisaDocumentStorage(@Value("${app.upload-dir:uploads}") String uploadDirectory) {
        this.earlierFiles = Path.of(uploadDirectory)
                .toAbsolutePath()
                .normalize()
                .resolve("visa-approvals");
    }

    /** The uploaded document, or null when there is none. */
    public Document read(MultipartFile upload) {
        if (upload == null || upload.isEmpty()) return null;
        if (upload.getSize() > MAX_SIZE_BYTES) {
            throw invalid("Approval document must be 5 MB or smaller");
        }
        try {
            byte[] content = upload.getBytes();
            if (contentType(content) == null) {
                throw invalid("Approval document must be a PDF, JPEG, PNG, or WebP file");
            }
            return new Document(content, name(upload.getOriginalFilename()));
        } catch (IOException exception) {
            throw invalid("Unable to read the approval document");
        }
    }

    /** A document stored as a file, or null when the address or the file is gone. */
    public byte[] earlierFile(String url) {
        if (url == null || !url.startsWith(FILE_URL)
                || !FILE_NAME.matcher(url.substring(FILE_URL.length())).matches()) {
            return null;
        }
        try {
            Path file = earlierFiles.resolve(url.substring(FILE_URL.length()));
            return Files.isRegularFile(file) ? Files.readAllBytes(file) : null;
        } catch (IOException exception) {
            return null;
        }
    }

    /** By content, never by what the browser claimed; null when it is not supported. */
    static String contentType(byte[] content) {
        return new String(content, 0, Math.min(5, content.length), StandardCharsets.ISO_8859_1)
                .equals("%PDF-") ? "application/pdf" : ProfilePhotoStorage.imageType(content);
    }

    private static String name(String raw) {
        String name = raw == null ? "" : raw.replace('\\', '/');
        name = name.substring(name.lastIndexOf('/') + 1).replaceAll("\\p{Cntrl}", "").trim();
        if (name.isEmpty()) return "visa-approval";
        return name.length() > 255 ? name.substring(0, 255) : name;
    }

    private static ResponseStatusException invalid(String message) {
        return new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, message);
    }
}

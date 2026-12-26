package com.scoutly.api;

import java.io.IOException;
import java.time.Duration;

import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

/** Serves the pictures {@link ProfilePhotoStorage} keeps. */
@RestController
public class UploadedImageController {
    private final ProfilePhotoStorage images;

    public UploadedImageController(ProfilePhotoStorage images) {
        this.images = images;
    }

    @GetMapping("/uploads/{name:" + ProfilePhotoStorage.FILE_NAME + "}")
    public ResponseEntity<byte[]> image(@PathVariable String name) throws IOException {
        ProfilePhotoStorage.StoredImage image = images.load(name);
        if (image == null) return ResponseEntity.notFound().build();
        // A picture never changes: a new one gets a new name.
        return ResponseEntity.ok()
                .cacheControl(CacheControl.maxAge(Duration.ofDays(30)).cachePrivate().immutable())
                .contentType(MediaType.parseMediaType(image.contentType()))
                .body(image.content());
    }
}

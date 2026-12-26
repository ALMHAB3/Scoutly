package com.scoutly.api;

import java.nio.file.Files;
import java.nio.file.Path;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.web.server.ResponseStatusException;

class ProfilePhotoStorageTest {
    @TempDir
    Path uploadDirectory;

    @Test
    void withoutTheTableAPhotoIsStillStoredAndServedFromTheDisk() throws Exception {
        ProfilePhotoStorage storage = storage();
        byte[] contents = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n', 1};
        MockMultipartFile photo = new MockMultipartFile(
                "photo", "../../avatar.png", "image/png", contents);

        String photoUrl = storage.store(photo);
        Path savedFile = uploadDirectory.resolve(photoUrl.substring("/uploads/".length()));

        assertTrue(photoUrl.startsWith("/uploads/"));
        assertTrue(savedFile.getFileName().toString().endsWith(".png"));
        assertArrayEquals(contents, Files.readAllBytes(savedFile));
        assertArrayEquals(contents,
                storage.load(savedFile.getFileName().toString()).content());
        assertNull(storage.load("../secret.png"));
    }

    @Test
    void aFileThatIsNotAPictureIsRefusedWhateverItClaims() {
        MockMultipartFile page = new MockMultipartFile(
                "photo", "a.png", "image/png", "<script>".getBytes());
        assertThrows(ResponseStatusException.class, () -> storage().store(page));
    }

    @SuppressWarnings("unchecked")
    private ProfilePhotoStorage storage() {
        return new ProfilePhotoStorage(uploadDirectory.toString(),
                mock(JdbcTemplate.class), mock(ObjectProvider.class));
    }
}
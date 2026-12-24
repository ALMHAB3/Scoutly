package com.scoutly.api;

import java.util.List;
import java.util.function.Consumer;
import java.util.regex.Pattern;

/**
 * Holds back the start of a reply until its language is clear, so a reply in
 * the wrong one is never shown: small models sometimes ignore the instruction.
 */
final class ReplyLanguageGate implements Consumer<String> {
    /** Letters read before deciding: about two lines of text. */
    private static final int SAMPLE_LETTERS = 80;
    private static final Pattern NAMES_A_LANGUAGE = Pattern.compile(
            "arabic|english|عربي|العربية|انجليزي|إنجليزي|انكليزي|إنكليزي",
            Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE);

    /** Stops the stream; nothing of this reply has reached the user. */
    static final class WrongLanguageException extends RuntimeException {
        WrongLanguageException() {
            super("The reply is in the wrong language", null, false, false);
        }
    }

    private final String expected;
    private final Consumer<String> next;
    private final StringBuilder held = new StringBuilder();
    private boolean open;

    /** @param expected "ar", "en" (not Arabic), or "" to let everything pass */
    ReplyLanguageGate(String expected, Consumer<String> next) {
        this.expected = expected;
        this.next = next;
        this.open = expected.isEmpty();
    }

    /**
     * The language to hold the reply to. None when the user mentioned a
     * language anywhere in the chat: they may have asked for the other one.
     */
    static String expected(List<GoogleGeminiChatService.ChatTurn> history, String detected) {
        for (GoogleGeminiChatService.ChatTurn turn : history) {
            if (!"model".equalsIgnoreCase(turn.role())
                    && NAMES_A_LANGUAGE.matcher(turn.text()).find()) {
                return "";
            }
        }
        return detected;
    }

    @Override
    public void accept(String delta) {
        if (open) {
            next.accept(delta);
            return;
        }
        held.append(delta);
        if (held.codePoints().filter(Character::isLetter).count() < SAMPLE_LETTERS) return;
        if (wrong()) throw new WrongLanguageException();
        release();
    }

    /** The reply ended: judges a short one that is still held. */
    void finish() {
        if (open) return;
        if (wrong()) throw new WrongLanguageException();
        release();
    }

    String heldText() {
        return held.toString();
    }

    private void release() {
        open = true;
        if (!held.isEmpty()) next.accept(held.toString());
        held.setLength(0);
    }

    private boolean wrong() {
        long letters = held.codePoints().filter(Character::isLetter).count();
        if (letters == 0) return false;
        long arabic = held.codePoints().filter(point -> Character.isLetter(point)
                && Character.UnicodeScript.of(point) == Character.UnicodeScript.ARABIC).count();
        // Names of places and hotels may stay in the other script.
        return "en".equals(expected) ? arabic * 10 > letters * 3 : arabic * 10 < letters;
    }
}

package com.scoutly.api;

/** Reads values from outside services, which may send a number as text. */
final class ProviderValues {
    private ProviderValues() { }

    static Double number(Object value) {
        if (value instanceof Number number) return number.doubleValue();
        if (value instanceof String string) {
            try {
                return Double.parseDouble(string);
            } catch (NumberFormatException ignored) {
                return null;
            }
        }
        return null;
    }
}

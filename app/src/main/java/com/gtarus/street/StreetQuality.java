package com.gtarus.street;

import com.badlogic.gdx.Preferences;

final class StreetQuality {
    enum Profile {
        LOW("Low", 30, .56f, .72f, 85, 112, 2, 0, 0, 9, 18, false),
        MEDIUM("Medium", 30, .62f, .82f, 105, 145, 3, 512, 38, 15, 28, false),
        HIGH("High", 60, .69f, .92f, 125, 172, 3, 1024, 48, 23, 42, true),
        ULTRA("Ultra", 60, .75f, 1f, 150, 210, 4, 2048, 58, 34, 64, true);

        final String label;
        final int targetFps;
        final float minScale, maxScale, minDistance, maxDistance;
        final int chunkRadius, shadowSize, vehicleLimit, walkerLimit;
        final float shadowDistance;
        final boolean bloom;

        Profile(String label, int targetFps, float minScale, float maxScale,
                float minDistance, float maxDistance, int chunkRadius, int shadowSize,
                float shadowDistance, int vehicleLimit, int walkerLimit, boolean bloom) {
            this.label = label;
            this.targetFps = targetFps;
            this.minScale = minScale;
            this.maxScale = maxScale;
            this.minDistance = minDistance;
            this.maxDistance = maxDistance;
            this.chunkRadius = chunkRadius;
            this.shadowSize = shadowSize;
            this.shadowDistance = shadowDistance;
            this.vehicleLimit = vehicleLimit;
            this.walkerLimit = walkerLimit;
            this.bloom = bloom;
        }
    }

    private static final String PREFERENCE_KEY = "graphics-profile";
    private static final Profile[] PROFILES = Profile.values();
    private static final int SCALE_STEPS = 4;
    private Profile profile = Profile.LOW;
    private int scaleStep = SCALE_STEPS;
    private float slowSeconds, fastSeconds, meanFrameSeconds;

    Profile profile() {
        return profile;
    }

    void restore(Preferences preferences) {
        // The old two-position switch mapped to either no shadows or the highest-cost mode.
        Profile fallback = preferences.getBoolean("quality", false) ? Profile.MEDIUM : Profile.LOW;
        String selection = preferences.getString(PREFERENCE_KEY, fallback.name());
        for (Profile candidate : PROFILES) {
            if (candidate.name().equals(selection)) {
                select(candidate);
                return;
            }
        }
        select(fallback);
    }

    void save(Preferences preferences) {
        preferences.putString(PREFERENCE_KEY, profile.name());
    }

    void cycle() {
        select(PROFILES[(profile.ordinal() + 1) % PROFILES.length]);
    }

    void select(Profile selection) {
        profile = selection;
        scaleStep = SCALE_STEPS;
        resetTiming();
    }

    void resetTiming() {
        slowSeconds = 0;
        fastSeconds = 0;
        meanFrameSeconds = 1f / profile.targetFps;
    }

    void sample(float frameSeconds) {
        if (!Float.isFinite(frameSeconds) || frameSeconds <= 0) return;
        float sample = Math.min(frameSeconds, .25f);
        float targetSeconds = 1f / profile.targetFps;
        if (meanFrameSeconds <= 0) meanFrameSeconds = targetSeconds;
        meanFrameSeconds += (sample - meanFrameSeconds) * Math.min(1f, sample * 4f);
        if (meanFrameSeconds > targetSeconds * 1.12f) {
            fastSeconds = 0;
            slowSeconds += sample;
            if (slowSeconds >= 1.25f) {
                scaleStep = Math.max(0, scaleStep - 1);
                slowSeconds = 0;
            }
        } else if (meanFrameSeconds < targetSeconds * 1.03f) {
            slowSeconds = 0;
            fastSeconds += sample;
            if (fastSeconds >= 6f) {
                scaleStep = Math.min(SCALE_STEPS, scaleStep + 1);
                fastSeconds = 0;
            }
        } else {
            slowSeconds = fastSeconds = 0;
        }
    }

    float renderScale() {
        return profile.minScale + (profile.maxScale - profile.minScale) * scaleStep / SCALE_STEPS;
    }

    float drawDistance() {
        return profile.minDistance + (profile.maxDistance - profile.minDistance) * scaleStep / SCALE_STEPS;
    }
}

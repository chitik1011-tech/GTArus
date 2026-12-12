package com.gtarus.street;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class StreetQualityTest {
    private static final float DELTA = .001f;

    @Test
    public void sustainedSlowFramesLowerQualityWithinProfileLimits() {
        StreetQuality quality = new StreetQuality();
        quality.select(StreetQuality.Profile.HIGH);
        float initialDistance = quality.drawDistance();

        sampleFrames(quality, 20, 45);
        assertTrue(quality.renderScale() < quality.profile().maxScale);
        assertTrue(quality.drawDistance() < initialDistance);

        sampleFrames(quality, 20, 250);
        assertEquals(quality.profile().minScale, quality.renderScale(), DELTA);
        assertEquals(quality.profile().minDistance, quality.drawDistance(), DELTA);
    }

    @Test
    public void oneSlowFrameDoesNotResizeAndRecoveryIsGradual() {
        StreetQuality quality = new StreetQuality();
        quality.sample(.3f);
        sampleFrames(quality, 60, 120);
        assertEquals(quality.profile().maxScale, quality.renderScale(), DELTA);

        sampleFrames(quality, 20, 250);
        float minimum = quality.renderScale();
        sampleFrames(quality, 60, 180);
        assertEquals(minimum, quality.renderScale(), DELTA);
        sampleFrames(quality, 60, 300);
        assertTrue(quality.renderScale() > minimum);
        assertTrue(quality.renderScale() < quality.profile().maxScale);
    }

    @Test
    public void lowProfileUsesNoShadowMapAndCyclingWraps() {
        StreetQuality quality = new StreetQuality();
        assertEquals(StreetQuality.Profile.LOW, quality.profile());
        assertEquals(0, quality.profile().shadowSize);
        for (int step = 0; step < 3; step++) quality.cycle();
        assertEquals(StreetQuality.Profile.ULTRA, quality.profile());
        quality.cycle();
        assertEquals(StreetQuality.Profile.LOW, quality.profile());
    }

    private static void sampleFrames(StreetQuality quality, int fps, int frames) {
        for (int frame = 0; frame < frames; frame++) quality.sample(1f / fps);
    }
}

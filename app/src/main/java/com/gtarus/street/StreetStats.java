package com.gtarus.street;

import android.os.Debug;
import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.Preferences;
import com.badlogic.gdx.graphics.g2d.BitmapFont;
import com.badlogic.gdx.graphics.g2d.SpriteBatch;
import com.badlogic.gdx.graphics.profiling.GLProfiler;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

final class StreetStats {
    private static final String PREFERENCE_KEY = "graphics-diagnostics";
    private static final long MEBIBYTE = 1024L * 1024L;
    private final GLProfiler profiler = new GLProfiler(Gdx.graphics);
    private final Runtime runtime = Runtime.getRuntime();
    private final StringBuilder timing = new StringBuilder(48);
    private final StringBuilder objects = new StringBuilder(56);
    private final StringBuilder memory = new StringBuilder(56);
    private ExecutorService memorySampler;
    private volatile long pssKiB = -1;
    private float elapsedSeconds, memorySeconds = 4f;
    private int frames;

    boolean enabled() {
        return profiler.isEnabled();
    }

    void restore(Preferences preferences) {
        if (preferences.getBoolean(PREFERENCE_KEY, false) != enabled()) toggle();
    }

    void save(Preferences preferences) {
        preferences.putBoolean(PREFERENCE_KEY, enabled());
    }

    void toggle() {
        if (enabled()) {
            profiler.disable();
        } else {
            profiler.enable();
            profiler.reset();
            elapsedSeconds = 0;
            frames = 0;
        }
    }

    void beginFrame(float rawFrameSeconds) {
        if (!enabled()) return;
        profiler.reset();
        if (Float.isFinite(rawFrameSeconds) && rawFrameSeconds > 0) {
            elapsedSeconds += rawFrameSeconds;
            memorySeconds += rawFrameSeconds;
            frames++;
        }
    }

    void endFrame(int submittedObjects, int chunks, int vehicles, int walkers, float renderScale) {
        if (!enabled() || frames == 0) return;
        if (memorySeconds >= 4f) {
            memorySeconds = 0;
            if (memorySampler == null) {
                memorySampler = Executors.newSingleThreadExecutor(task -> {
                    Thread thread = new Thread(task, "GTArus memory sampler");
                    thread.setDaemon(true);
                    return thread;
                });
            }
            memorySampler.execute(() -> pssKiB = Debug.getPss());
        }
        if (elapsedSeconds < .5f) return;
        int frameTenths = Math.round(elapsedSeconds * 10_000 / frames);
        timing.setLength(0);
        timing.append(Math.round(frames / elapsedSeconds)).append(" FPS  |  ")
                .append(frameTenths / 10).append('.').append(frameTenths % 10).append(" ms  |  ")
                .append(profiler.getDrawCalls()).append(" draws");
        objects.setLength(0);
        objects.append(submittedObjects).append(" submits  |  ").append(chunks).append(" chunks  |  ")
                .append(vehicles).append(" cars  |  ").append(walkers).append(" NPC");
        memory.setLength(0);
        long processKiB = pssKiB;
        if (processKiB > 0) memory.append(processKiB / 1024).append(" MiB PSS  |  ");
        memory.append((runtime.totalMemory() - runtime.freeMemory()) / MEBIBYTE)
                .append(" MiB heap  |  ").append(Math.round(renderScale * 100)).append("% render scale");
        elapsedSeconds = 0;
        frames = 0;
    }

    void draw(BitmapFont font, SpriteBatch sprites, float x, float y) {
        if (!enabled() || timing.length() == 0) return;
        float scaleX = font.getData().scaleX, scaleY = font.getData().scaleY;
        font.getData().setScale(.73f);
        font.draw(sprites, timing, x, y);
        font.draw(sprites, objects, x, y - 15);
        font.draw(sprites, memory, x, y - 30);
        font.getData().setScale(scaleX, scaleY);
    }

    void dispose() {
        if (enabled()) profiler.disable();
        if (memorySampler != null) memorySampler.shutdownNow();
    }
}

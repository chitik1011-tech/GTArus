package com.gtarus.street;
import android.os.Bundle;
import android.view.WindowManager;
import com.badlogic.gdx.backends.android.AndroidApplication;
import com.badlogic.gdx.backends.android.AndroidApplicationConfiguration;

public class MainActivity extends AndroidApplication {
 @Override public void onCreate(Bundle state) {
  super.onCreate(state);
  getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
  AndroidApplicationConfiguration cfg = new AndroidApplicationConfiguration();
  cfg.useImmersiveMode = true;
  cfg.useAccelerometer = false;
  cfg.useCompass = false;
  cfg.depth = 16;
  cfg.stencil = 0;
  cfg.numSamples = 0;
  cfg.useGL30 = false;
  cfg.disableAudio = true;
  android.util.Log.i("GTArus", "Starting GLES2 compatibility mode");
  initialize(new StreetGame(), cfg);
 }
}

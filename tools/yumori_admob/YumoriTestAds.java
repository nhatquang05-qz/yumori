package com.yumori.adtest;

import android.app.Activity;
import android.content.pm.ApplicationInfo;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;
import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import java.util.Collections;
import java.util.Set;

/** Only packaged in the standalone Yumori Android test template. */
public final class YumoriTestAds extends GodotPlugin {
    private static final String TAG = "YumoriTestAds";
    private static final String UNIT = "ca-app-pub-3940256099942544/5224354917";
    private final Handler main = new Handler(Looper.getMainLooper());
    private volatile boolean dead;
    private boolean initializing, initialized;
    private String waiting;
    private RewardedAd ready;
    private volatile long since;

    public YumoriTestAds(Godot godot) { super(godot); }
    @Override public String getPluginName() { return TAG; }
    @Override public Set<SignalInfo> getPluginSignals() {
        return Collections.singleton(new SignalInfo("test_ads_event", String.class, String.class, String.class));
    }

    private boolean allowed(Activity a) {
        return !dead && a != null && !a.isDestroyed() && !a.isFinishing()
            && "com.yumori.resort.adtest".equals(a.getPackageName())
            && (a.getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
    }

    private void event(String type, String id, String code) {
        if (dead) return;
        Log.i(TAG, type + " " + code);
        emitSignal("test_ads_event", type, id, code);
    }

    @UsedByGodot public void loadTest(String token) {
        main.post(() -> {
            Activity a = getActivity();
            if (!allowed(a)) { event("load_error", token, "activity"); return; }
            waiting = token;
            main.postDelayed(() -> finishLoad(token, null, "timeout"), 60000L);
            if (initialized) { request(token); return; }
            if (initializing) return;
            initializing = true;
            try {
                MobileAds.initialize(a, status -> main.post(() -> {
                    if (dead) return;
                    initializing = false;
                    initialized = true;
                    if (waiting != null) request(waiting);
                }));
            } catch (RuntimeException e) {
                initializing = false;
                finishLoad(token, null, e.getClass().getSimpleName());
            }
        });
    }

    private void request(String token) {
        Activity a = getActivity();
        if (!allowed(a)) { finishLoad(token, null, "activity"); return; }
        try {
            RewardedAd.load(a, UNIT, new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
                @Override public void onAdLoaded(RewardedAd ad) {
                    finishLoad(token, ad, "demo");
                }
                @Override public void onAdFailedToLoad(LoadAdError e) {
                    finishLoad(token, null, "code=" + e.getCode());
                }
            });
        } catch (RuntimeException e) {
            finishLoad(token, null, e.getClass().getSimpleName());
        }
    }

    private void finishLoad(String token, RewardedAd ad, String code) {
        if (dead || !token.equals(waiting)) return;
        waiting = null;
        ready = ad;
        since = SystemClock.elapsedRealtime();
        event(ad == null ? "load_error" : "loaded", token, code);
    }

    // elapsedRealtime includes time spent asleep. No Activity access on the Godot thread.
    @UsedByGodot public int ageTest() {
        return (int) Math.min(Integer.MAX_VALUE, SystemClock.elapsedRealtime() - since);
    }

    @UsedByGodot public void showTest(String id) {
        main.post(() -> {
            Activity a = getActivity();
            RewardedAd ad = ready;
            ready = null;
            if (!allowed(a)) {
                event("show_error", id, "invalid_activity");
                return;
            }
            if (ad == null) {
                event("show_error", id, "not_loaded");
                return;
            }
            if (ageTest() > 3300000) {
                event("show_error", id, "expired");
                return;
            }
            try {
                ad.setFullScreenContentCallback(new FullScreenContentCallback() {
                    @Override public void onAdShowedFullScreenContent() { Log.i(TAG, "shown"); }
                    @Override public void onAdDismissedFullScreenContent() { event("closed", id, ""); }
                    @Override public void onAdFailedToShowFullScreenContent(AdError e) {
                        event("show_error", id, "code=" + e.getCode());
                    }
                });
                ad.show(a, reward -> event("earned", id, ""));
            } catch (RuntimeException e) {
                event("show_error", id, e.getClass().getSimpleName());
            }
        });
    }

    @Override public void onMainDestroy() {
        dead = true;
        main.removeCallbacksAndMessages(null);
        ready = null;
        waiting = null;
    }
}

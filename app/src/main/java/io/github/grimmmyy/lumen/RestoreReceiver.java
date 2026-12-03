package io.github.grimmmyy.lumen;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Base64;
import android.util.Log;

/**
 * Restores a settings backup sent over ADB by the setup script, as base64 in the
 * "data" extra. The manifest requires android.permission.DUMP to send it, which
 * the ADB shell has and ordinary apps can't get.
 */
public final class RestoreReceiver extends BroadcastReceiver {
    /** Bumped on each restore, so a running home screen knows to reload. */
    static volatile int generation;

    @Override
    public void onReceive(Context ctx, Intent intent) {
        try {
            Backup.restore(ctx, Base64.decode(intent.getStringExtra("data"), Base64.DEFAULT));
            generation++;
            setResultCode(1);
        } catch (Exception e) {
            Log.w("Lumen", "restore failed: " + e);
            setResultCode(2);
        }
    }
}

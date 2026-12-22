/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;

import androidx.media3.session.DefaultMediaNotificationProvider;
import androidx.media3.session.MediaSession;
import androidx.media3.session.MediaSession.ControllerInfo;
import androidx.media3.session.MediaSessionService;

import com.brave.playlist.util.ConstantUtils;

/**
 * Music Browser: {@link FairPlayer} in the notification, on the lock screen, and for headphones and
 * watches, with the song's own title, artist and cover. Keeps the app playing in the background.
 */
public class FairPlaybackService extends MediaSessionService {
    /** Brave's own player service has the default names, in the same process. */
    private static final String SESSION_ID = "fair";

    private static final int NOTIFICATION_ID = 1002;

    private MediaSession mSession;

    @Override
    public void onCreate() {
        super.onCreate();
        setMediaNotificationProvider(
                new DefaultMediaNotificationProvider(
                        this,
                        session -> NOTIFICATION_ID,
                        DefaultMediaNotificationProvider.DEFAULT_CHANNEL_ID,
                        DefaultMediaNotificationProvider.DEFAULT_CHANNEL_NAME_RESOURCE_ID));
        mSession =
                new MediaSession.Builder(this, FairPlayer.get(this).player())
                        .setId(SESSION_ID)
                        .setSessionActivity(openMusic())
                        .build();
        // The notification must not wait for a controller to ask for the session.
        addSession(mSession);
    }

    private PendingIntent openMusic() {
        Intent intent = new Intent(this, PlaylistHostActivity.class);
        intent.putExtra(ConstantUtils.PLAYLIST_ID, ConstantUtils.DEFAULT_PLAYLIST);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        return PendingIntent.getActivity(
                this, 0, intent, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }

    /** Not brought back by the system after the app's process ended: a relaunch is silent. */
    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        super.onStartCommand(intent, flags, startId);
        return Service.START_NOT_STICKY;
    }

    @Override
    public MediaSession onGetSession(ControllerInfo controller) {
        return mSession;
    }

    /** Swiped away: a song that plays goes on, a paused one leaves. */
    @Override
    public void onTaskRemoved(Intent rootIntent) {
        if (!FairPlayer.get(this).wantsToPlay()) stopSelf();
    }

    @Override
    public void onDestroy() {
        mSession.release();
        mSession = null;
        super.onDestroy();
    }
}

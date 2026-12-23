/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.content.Intent;

import com.brave.playlist.enums.HlsContentStatus;
import com.brave.playlist.local_database.PlaylistRepository;
import com.brave.playlist.model.HlsContentQueueModel;
import com.brave.playlist.util.PlaylistUtils;

import org.chromium.base.task.PostTask;
import org.chromium.base.task.TaskTraits;
import org.chromium.chrome.browser.playlist.hls_content.HlsService;
import org.chromium.chrome.browser.playlist.hls_content.HlsServiceImpl;
import org.chromium.playlist.mojom.PlaylistService;

/**
 * Music Browser: some songs come as a list of parts (HLS). Brave's service joins them to one file;
 * its queue was filled by Brave's own library screen, which we no longer show.
 */
final class FairStreamJoiner {
    static void join(Context context, String id) {
        PostTask.postTask(
                TaskTraits.BEST_EFFORT_MAY_BLOCK,
                () -> {
                    PlaylistRepository queue = new PlaylistRepository(context);
                    if (!queue.isHlsContentQueueModelExists(id)) {
                        queue.insertHlsContentQueueModel(
                                new HlsContentQueueModel(id, HlsContentStatus.NOT_READY.name()));
                    }
                    PlaylistUtils.checkAndStartHlsDownload(context);
                });
    }

    /** A deleted song must leave the queue: the service can't get past one that is gone. */
    static void forget(Context context, PlaylistService service, String id) {
        PostTask.postTask(
                TaskTraits.BEST_EFFORT_MAY_BLOCK,
                () -> {
                    PlaylistRepository queue = new PlaylistRepository(context);
                    if (!queue.isHlsContentQueueModelExists(id)) return;
                    queue.deleteHlsContentQueueModel(id);
                    if (!id.equals(HlsServiceImpl.currentDownloadingPlaylistItemId)) return;
                    HlsServiceImpl.currentDownloadingPlaylistItemId = "";
                    service.cancelQuery(id);
                    context.stopService(new Intent(context, HlsService.class));
                    PlaylistUtils.checkAndStartHlsDownload(context);
                });
    }

    private FairStreamJoiner() {}
}

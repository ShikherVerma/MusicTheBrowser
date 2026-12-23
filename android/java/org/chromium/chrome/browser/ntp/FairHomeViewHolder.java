/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.ntp;

import android.app.Activity;
import android.view.ViewGroup;

import androidx.recyclerview.widget.RecyclerView;

import org.chromium.chrome.browser.playlist.FairHomeView;

/** Music Browser: Home, in the one slot of Brave's new-tab page that shows. */
final class FairHomeViewHolder extends RecyclerView.ViewHolder {
    FairHomeViewHolder(Activity activity) {
        super(new FairHomeView(activity));
        itemView.setLayoutParams(
                new RecyclerView.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
    }
}

/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.drawable.InsetDrawable;
import android.text.InputType;
import android.view.WindowManager;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.FrameLayout;

import androidx.annotation.StringRes;
import androidx.appcompat.app.AlertDialog;

import org.chromium.base.Callback;
import org.chromium.chrome.R;
import org.chromium.chrome.browser.playlist.FairLibrary.FairPlaylist;

import java.util.Collection;
import java.util.List;

/** Music Browser: the questions Music asks. */
final class FairDialogs {
    private static AlertDialog.Builder builder(Context context) {
        return new AlertDialog.Builder(context, R.style.ThemeOverlay_BrowserUI_AlertDialog);
    }

    private static void show(Context context, AlertDialog dialog) {
        dialog.show();
        if (dialog.getWindow() != null) {
            dialog.getWindow()
                    .setBackgroundDrawable(
                            new InsetDrawable(
                                    FairStyle.fill(context, R.color.fair_raised, 14),
                                    FairStyle.dp(context, 16)));
        }
        for (int which : new int[] {AlertDialog.BUTTON_POSITIVE, AlertDialog.BUTTON_NEGATIVE}) {
            if (dialog.getButton(which) == null) continue;
            dialog.getButton(which)
                    .setTextColor(
                            context.getColor(
                                    which == AlertDialog.BUTTON_POSITIVE
                                            ? R.color.fair_accent
                                            : R.color.fair_ink));
        }
    }

    private static void confirm(
            Context context, CharSequence title, @StringRes int body, Runnable onDelete) {
        show(
                context,
                builder(context)
                        .setTitle(title)
                        .setMessage(body)
                        .setPositiveButton(R.string.delete, (dialog, which) -> onDelete.run())
                        .setNegativeButton(R.string.cancel, null)
                        .create());
    }

    static void deleteSongs(Context context, Collection<String> ids, Runnable onDeleted) {
        FairLibrary library = FairLibrary.get(context);
        if (ids.isEmpty()) return;
        String title;
        if (ids.size() == 1) {
            FairSong song = library.song(ids.iterator().next());
            if (song == null) return;
            title =
                    context.getString(
                            R.string.fair_delete_song, FairStyle.nameInSentence(song.title));
        } else {
            title =
                    context.getResources()
                            .getQuantityString(
                                    R.plurals.fair_delete_songs,
                                    ids.size(),
                                    FairMusic.number(ids.size()));
        }
        confirm(
                context,
                title,
                ids.size() == 1 ? R.string.fair_delete_body_one : R.string.fair_delete_body,
                () -> {
                    library.delete(ids);
                    onDeleted.run();
                });
    }

    static void deletePlaylist(Context context, FairPlaylist playlist, Runnable onDeleted) {
        confirm(
                context,
                context.getString(
                        R.string.fair_delete_song, FairStyle.nameInSentence(playlist.name)),
                R.string.fair_delete_playlist_body,
                () -> {
                    FairLibrary.get(context).deletePlaylist(playlist);
                    onDeleted.run();
                });
    }

    static void renamePlaylist(Context context, FairPlaylist playlist) {
        askName(
                context,
                R.string.fair_rename_playlist,
                playlist.name,
                name -> FairLibrary.get(context).renamePlaylist(playlist.id, name));
    }

    /** {@code ids} are its first songs; may be empty. */
    static void newPlaylist(Context context, Collection<String> ids, Runnable onMade) {
        askName(
                context,
                R.string.fair_new_playlist,
                "",
                name -> {
                    FairLibrary.get(context).createPlaylist(name, ids);
                    onMade.run();
                });
    }

    /** Asks for one of the playlists, or a new one. */
    static void addToPlaylist(Context context, Collection<String> ids, Runnable onAdded) {
        FairLibrary library = FairLibrary.get(context);
        List<FairPlaylist> playlists = library.playlists();
        if (ids.isEmpty()) return;
        if (playlists.isEmpty()) {
            newPlaylist(context, ids, onAdded);
            return;
        }
        CharSequence[] names = new CharSequence[playlists.size() + 1];
        for (int i = 0; i < playlists.size(); i++) names[i] = playlists.get(i).name;
        names[playlists.size()] = context.getString(R.string.fair_new_playlist);
        show(
                context,
                builder(context)
                        .setTitle(R.string.fair_add_to_playlist)
                        .setItems(
                                names,
                                (dialog, which) -> {
                                    if (which == playlists.size()) {
                                        newPlaylist(context, ids, onAdded);
                                    } else {
                                        library.addToPlaylist(playlists.get(which).id, ids);
                                        onAdded.run();
                                    }
                                })
                        .setNegativeButton(R.string.cancel, null)
                        .create());
    }

    /** One of several; {@code chosen} is the one in use. */
    static void choose(
            Context context,
            @StringRes int title,
            String[] names,
            int chosen,
            Callback<Integer> onChosen) {
        show(
                context,
                builder(context)
                        .setTitle(title)
                        .setSingleChoiceItems(
                                names,
                                chosen,
                                (dialog, which) -> {
                                    dialog.dismiss();
                                    onChosen.onResult(which);
                                })
                        .setNegativeButton(R.string.cancel, null)
                        .create());
    }

    private static void askName(
            Context context, @StringRes int title, String name, Callback<String> onNamed) {
        EditText field = new EditText(context);
        field.setSingleLine(true);
        field.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        field.setImeOptions(EditorInfo.IME_ACTION_DONE);
        field.setHint(R.string.fair_playlist_name);
        field.setText(name);
        field.setSelection(field.length());
        field.setTextColor(context.getColor(R.color.fair_ink));
        field.setHintTextColor(context.getColor(R.color.fair_ink_secondary));
        field.setBackgroundTintList(ColorStateList.valueOf(context.getColor(R.color.fair_accent)));
        FrameLayout around = new FrameLayout(context);
        int side = FairStyle.dp(context, 20);
        around.setPadding(side, FairStyle.dp(context, 8), side, 0);
        around.addView(field);
        AlertDialog dialog =
                builder(context)
                        .setTitle(title)
                        .setView(around)
                        .setPositiveButton(
                                R.string.save,
                                (shown, which) -> {
                                    String typed = field.getText().toString().trim();
                                    if (!typed.isEmpty()) onNamed.onResult(typed);
                                })
                        .setNegativeButton(R.string.cancel, null)
                        .create();
        field.setOnEditorActionListener(
                (view, action, event) -> {
                    if (action != EditorInfo.IME_ACTION_DONE) return false;
                    dialog.getButton(AlertDialog.BUTTON_POSITIVE).performClick();
                    return true;
                });
        if (dialog.getWindow() != null) {
            dialog.getWindow()
                    .setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE);
        }
        show(context, dialog);
        field.requestFocus();
    }

    private FairDialogs() {}
}

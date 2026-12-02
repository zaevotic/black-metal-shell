#!/usr/bin/env python3
"""Native GTK3 image picker with live preview for black-metal-shell Profile avatar."""

import os
import sys

import gi
gi.require_version("Gtk", "3.0")
from gi.repository import GdkPixbuf, Gtk


def update_preview(dialog, preview_img):
    path = dialog.get_preview_filename()
    if not path or not os.path.isfile(path):
        dialog.set_preview_widget_active(False)
        return
    try:
        pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_scale(path, 220, 220, True)
        preview_img.set_from_pixbuf(pixbuf)
        dialog.set_preview_widget_active(True)
    except Exception:
        dialog.set_preview_widget_active(False)


def main():
    dialog = Gtk.FileChooserDialog(
        title="Choose Profile Picture",
        action=Gtk.FileChooserAction.OPEN,
    )
    dialog.add_buttons(
        Gtk.STOCK_CANCEL, Gtk.ResponseType.CANCEL,
        Gtk.STOCK_OPEN, Gtk.ResponseType.OK,
    )

    pics = os.path.expanduser("~/Pictures")
    dialog.set_current_folder(pics if os.path.isdir(pics) else os.path.expanduser("~"))

    flt = Gtk.FileFilter()
    flt.set_name("Images (PNG, JPG, WebP, GIF)")
    for pat in ("*.png", "*.jpg", "*.jpeg", "*.webp", "*.gif", "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"):
        flt.add_pattern(pat)
    dialog.add_filter(flt)

    preview_img = Gtk.Image()
    dialog.set_preview_widget(preview_img)
    dialog.connect("update-preview", update_preview, preview_img)

    resp = dialog.run()
    chosen = dialog.get_filename() if resp == Gtk.ResponseType.OK else ""
    dialog.destroy()
    while Gtk.events_pending():
        Gtk.main_iteration()

    if chosen:
        print(chosen)


if __name__ == "__main__":
    main()

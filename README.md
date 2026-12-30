# Video Size Limiter

A small native macOS app written in Swift, using SwiftUI and AppKit. Requires macOS 14 or newer and a local installation of **ffmpeg + ffprobe**. It discovers Homebrew, Nix, and PATH installations automatically; videos never leave your Mac.

## Use

1. Copy a video in Finder with **⌘C** or copy its full path or file URL. Open **Video Size Limiter.app** or bring it to the front.
2. Check the suggested filename and folder. Press **Return** to use the video or **Esc** to dismiss the suggestion. You can also drop a video onto the window or Dock icon, choose a file with **⌘O**, paste with **⌘V**, or use Finder's Open With.
3. Enter the maximum size in **MB** (starts at **50 MB** for each video), choose an output format, and press Return. One MB is 1,000,000 bytes. Decimal sizes and a decimal comma are supported.
4. The app verifies the finished file is **strictly below** the limit, saves it in `~/Documents/Videos`, and shows it in the app window. Drag the video from there straight into another app. Dragging makes a copy, so the saved file stays in place. **Show in Finder** is available if you need the folder.

When Video Editor sends an export, the limiter opens the edited video at the size and format controls. If the limiter is already reading or compressing a video, the new file opens in a separate instance so the current job can finish.

The app checks the clipboard on activation when ready for a video, including after a completed compression. It suggests readable local files with recognized video extensions. Dismissing a suggestion leaves the clipboard intact and hides that item until you copy again or relaunch the app. If macOS asks for clipboard access, allow it for automatic suggestions.

During compression, Frame Press squeezes a stack of video frames as the percentage advances. The current pass and size limit stay visible. Expand **FFmpeg commands** to see each pass and retry, with flags in blue and values in orange. Use **Copy all** for shell-quoted commands. The history remains available after completion and starts collapsed for each new compression.

Outputs use `original-name-compressed.ext`, adding a numeric suffix when necessary. Cancel terminates FFmpeg and removes the partial output.

## Instagram & Messenger

The default mode exports MP4 with progressive 8-bit H.264 (4:2:0) at a constant 30 fps, a closed GOP, and stereo AAC-LC at 48 kHz and 128 kbps when the source has audio. It places MP4 playback metadata at the front of the file and omits edit lists. The app converts files even when they start below the limit and verifies the finished video format and file size. The encoding settings follow [Meta's Instagram video specifications](https://developers.facebook.com/documentation/instagram-platform/instagram-graph-api/reference/ig-user/media#reels-specs).

Sharing mode exports the main video and the default audio track, or the first audio track if no default is marked. It applies the source orientation, converts to square pixels, and scales within 720–1920 pixels per side. It adds bars when needed to fit the picture into a Reel-friendly aspect ratio without cropping. HDR inputs tagged PQ or HLG are tone-mapped to SDR and require FFmpeg's `zscale` filter.

The size field is your export limit. The publishing or attachment option can impose its own size and duration limits. [Meta documents up to 100 MB for Messenger file attachments from a phone](https://about.fb.com/news/2024/04/hd-photos-shared-albums-and-more-on-messenger/).

## Keep original format

- Preserves the video codec, dimensions, pixel format, timing, and original container extension. No resizing or frame-rate reduction is requested. Automatic rotation is disabled for rotated sources so pixels are not transformed; FFmpeg carries the source display metadata forward.
- Copies files already under the limit without re-encoding.
- Copies audio, subtitles, attachments, and other streams rather than re-encoding them; requests preservation of metadata and chapters. Container-specific/private metadata is subject to FFmpeg's remuxing support. Encoding profile, encoder-specific settings, and compressed bitstream naturally change when re-encoding video.
- Supports size-targeted H.264, HEVC, VP8, VP9, AV1, MPEG-4 Part 2, and MPEG-2. Other codecs and files with multiple main video tracks produce an explicit error rather than silently changing codec or dropping tracks.
- H.264, VP8, VP9, and MPEG-4 use two-pass encoding. Other supported codecs use bitrate encoding with measured retries. A 3% initial safety allowance covers container overhead; measured overshoots trigger lower-bitrate retries. Final byte size and basic stream properties are checked before publishing the result.
- A target too small to preserve the audio/duration may be impossible. Increase the limit if asked. Quality at any given size depends on the source codec and content.
- Requires the matching software encoders in your FFmpeg build (`libx264`, `libx265`, `libvpx`, `libvpx-vp9`, or `libsvtav1`). The app reports FFmpeg's error when an encoder or container feature is unavailable.

## Build and test

With Xcode's Swift toolchain installed:

```sh
swift test
./scripts/install-app.sh
open '/Applications/Video Size Limiter.app'
```

The install script builds an ad-hoc signed release app and installs it at `/Applications/Video Size Limiter.app`, verifying the staged bundle before replacing the previous installation. Run it again after changes. Your account needs write access to `/Applications`. If the app is running, quit and reopen it after installation to use the new build.

For a build without installation, run `./scripts/build-app.sh`; the bundle is written to `build/Video Size Limiter.app`. Both scripts use the current Mac's architecture and installed FFmpeg; this is not a self-contained notarized distribution.

The package can also be opened directly in Xcode. `VideoSizeCore` contains the compression engine, and `VideoSizeLimiter` contains the native UI. Integration tests generate synthetic media and verify the sharing format, byte limits, orientation, original-format preservation, copying, collision handling, invalid input, and cancellation.

# `pingpong-video IN OUT`: IN played forwards, then backwards, without sound.
# The turning frames appear once, so OUT loops without a stutter.
#
# ffmpeg's `reverse` holds every decoded frame in memory (4K: 12 MB each), so
# the clip is cut into short chunks that are reversed one at a time.
{
  writeShellApplication,
  coreutils,
  ffmpeg-headless,
}:
writeShellApplication {
  name = "pingpong-video";
  runtimeInputs = [coreutils ffmpeg-headless];
  text = ''
    in=$1
    out=$2
    chunk_frames=32

    # Next to OUT: the chunks are too big for a /tmp in memory
    work=$(mktemp -d "$out.XXXXXX.tmp")
    trap 'rm -rf "$work"' EXIT

    run() { ffmpeg -nostdin -v error -y "$@"; }

    rate=$(ffprobe -v error -select_streams v:0 -show_entries stream=avg_frame_rate \
      -of default=nw=1:nk=1 "$in" | head -n1)

    # A keyframe every chunk_frames frames, and a new file at every keyframe
    run -i "$in" -map 0:v:0 -vf "fps=$rate,crop=trunc(iw/2)*2:trunc(ih/2)*2,format=yuv420p" \
      -c:v libx264 -preset veryfast -crf 10 -bf 0 \
      -g "$chunk_frames" -keyint_min "$chunk_frames" -sc_threshold 0 \
      -f segment -segment_time 0.001 -reset_timestamps 1 "$work/f%06d.mkv"

    chunks=("$work"/f*.mkv)
    last=$(ffprobe -v error -count_packets -select_streams v:0 \
      -show_entries stream=nb_read_packets -of default=nw=1:nk=1 "''${chunks[-1]}")
    frames=$(( (''${#chunks[@]} - 1) * chunk_frames + last ))

    for chunk in "''${chunks[@]}"; do
      printf "file '%s'\n" "''${chunk##*/}" >> "$work/list"
    done
    for (( i = ''${#chunks[@]} - 1; i >= 0; i-- )); do
      name=''${chunks[i]##*/}
      run -i "''${chunks[i]}" -vf reverse -c:v libx264 -preset veryfast -crf 10 -bf 0 "$work/r$name"
      printf "file 'r%s'\n" "$name" >> "$work/list"
    done

    # Drop the second copy of the last frame, and of the first
    run -f concat -i "$work/list" \
      -vf "select='not(eq(n,$frames))*lt(n,2*$frames-1)',setpts=N/($rate)/TB" -r "$rate" \
      -c:v libx264 -preset medium -crf 18 -movflags +faststart -f mp4 "$work/out"
    mv "$work/out" "$out"
  '';
}

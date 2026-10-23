from random import sample
import struct
import argparse
import wave
import sys
from os.path import splitext, split

BUFFER_SIZE = 128*28


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=
        """
        wav2vag - Convert a WAV file to a PlayStation VAG sound file.
        Based on PSX VAG-Packer 0.1 by bITmASTER.
        Available in C form online at https://github.com/ColdSauce/psxsdk/blob/master/tools/wav2vag.c
        """,
        epilog="This utility is based on PSX VAG-Packer by bITmASTER",
        formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("-i","--input",help="Path to wav input file",required=True)
    parser.add_argument("-o","--output",help="Output file name (if not provided, <input>.vag)")
    parser.add_argument("-L","--loop",help="Make a looping sample (when it ends it is played again)",
        action="store_true")
    parser.add_argument("-r","--raw", help="Output only data, without VAG header", action="store_true")
    parser.add_argument("-s8","--sraw8", help="Source is RAW data, in 8-bit format", action="store_true")
    parser.add_argument("-s16","--sraw16", help="Source is RAW data, in 16-bit format", action="store_true")
    parser.add_argument("-f","--freq", help="Force frequency in output VAG. Otherwise wav input frequency will be used.", type=int)

    args = parser.parse_args()

    enable_looping = args.loop
    raw_output = args.raw
    sraw8 = args.sraw8
    sraw16 = args.sraw16
    frequency = args.freq

    with wave.open(args.input, "rb") as wav_file:
        # Extract audio file properties
        channels = wav_file.getnchannels()
        sample_width = wav_file.getsampwidth()  # Bytes per sample
        framerate = wav_file.getframerate()     # Sample rate
        total_frames = wav_file.getnframes()

        # Read the actual audio frames as a bytes object
        raw_audio_bytes = wav_file.readframes(total_frames)

        print(f"Channels: {channels}, sample_width: {sample_width}, framerate:{framerate},total_frames:{total_frames}")

    if channels != 1:
        print("Wav file must only have one channel")
        sys.exit(1)
    if frequency is None:
        frequency = framerate

    if args.output is None:
        insep = splitext(args.input)
        outputfile = insep[0]+".vag"
    else:
        outputfile = args.output

    sample_len = total_frames

    with open(outputfile, "wb") as outfil:
        if not raw_output:
            # write header
            outfil.write(b"VAGp")
            outfil.write(struct.pack(">II", 0x20, 0x00)) # version and reserved 4-byte words

            # size must be multiple of 28.
            # blocks are 16 bytes with 2 byte headers.
            # each byte is two samples, so there are 14x2 = 28 samples
            # per block
            size = sample_len // 28
            if sample_len % 28 != 0:
                size = size + 1
            outfil.write(struct.pack(">I",16*(size+2))) # data size
            outfil.write(struct.pack(">I",frequency))
            outfil.write(bytes([0]*12)) # reserved
            internal_name = split(args.input)[-1]
            if len(internal_name) > 16:
                f,b = splitext(internal_name)
                internal_name = f[:10]+"~1"+b
            outfil.write(internal_name.encode())
            if len(internal_name) < 16:
                outfil.write(bytes([0]*(16-len(internal_name))))

        # write audio data
        flags = 6 if enable_looping else 0

        while sample_len > 0:
            size = min(BUFFER_SIZE, sample_len)

            if sample_width == 1:
                for i in range(size):

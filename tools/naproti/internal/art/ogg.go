package art

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"os"
)

// OggInfo is what QA needs from an Ogg file: the codec, its sample rate and the length.
type OggInfo struct {
	Codec   string // vorbis | opus
	Rate    int
	Seconds float64
}

// ReadOgg reads the pages of an Ogg Vorbis or Ogg Opus file: the first packet names the codec and rate,
// the last granule position gives the length. It decodes no audio.
func ReadOgg(path string) (OggInfo, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return OggInfo{}, err
	}
	return parseOgg(raw)
}

func parseOgg(raw []byte) (OggInfo, error) {
	var info OggInfo
	var first []byte
	var last int64 = -1
	preSkip := 0
	for off := 0; off < len(raw); {
		if len(raw)-off < 27 || !bytes.Equal(raw[off:off+4], []byte("OggS")) {
			return info, fmt.Errorf("not an Ogg page at byte %d", off)
		}
		granule := int64(binary.LittleEndian.Uint64(raw[off+6:]))
		n := int(raw[off+26])
		if len(raw)-off < 27+n {
			return info, errors.New("truncated Ogg page header")
		}
		size := 0
		for _, s := range raw[off+27 : off+27+n] {
			size += int(s)
		}
		data := off + 27 + n
		if len(raw)-data < size {
			return info, errors.New("truncated Ogg page")
		}
		if first == nil {
			first = raw[data : data+size]
		}
		if granule >= 0 {
			last = granule
		}
		off = data + size
	}
	switch {
	case len(first) >= 16 && bytes.Equal(first[:7], []byte("\x01vorbis")):
		info.Codec = "vorbis"
		info.Rate = int(binary.LittleEndian.Uint32(first[12:]))
	case len(first) >= 19 && bytes.Equal(first[:8], []byte("OpusHead")):
		info.Codec = "opus"
		info.Rate = 48000 // Opus granules always count 48 kHz samples
		preSkip = int(binary.LittleEndian.Uint16(first[10:]))
	default:
		return info, errors.New("neither Vorbis nor Opus")
	}
	if info.Rate <= 0 || last < 0 {
		return info, errors.New("no sample rate or granule position")
	}
	info.Seconds = float64(last-int64(preSkip)) / float64(info.Rate)
	return info, nil
}

package art

import (
	"fmt"
	"image"
	"image/png"
	"os"

	xdraw "golang.org/x/image/draw"
)

// loadPNG decodes a PNG into NRGBA.
func loadPNG(path string) (*image.NRGBA, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	img, err := png.Decode(f)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	if n, ok := img.(*image.NRGBA); ok && n.Rect.Min == (image.Point{}) {
		return n, nil
	}
	b := img.Bounds()
	n := image.NewNRGBA(image.Rect(0, 0, b.Dx(), b.Dy()))
	xdraw.Draw(n, n.Rect, img, b.Min, xdraw.Src)
	return n, nil
}

// isOpaque reports whether every pixel has full alpha.
func isOpaque(img *image.NRGBA) bool {
	for i := 3; i < len(img.Pix); i += 4 {
		if img.Pix[i] != 0xff {
			return false
		}
	}
	return true
}

// mask returns the opaque pixels (alpha >= cutoff) as a bitmap.
func mask(img *image.NRGBA, cutoff uint8) []bool {
	w, h := img.Rect.Dx(), img.Rect.Dy()
	m := make([]bool, w*h)
	for i := range m {
		m[i] = img.Pix[i*4+3] >= cutoff
	}
	return m
}

// opaqueBounds is the bounding box of the opaque pixels; empty when there are none.
func opaqueBounds(img *image.NRGBA, cutoff uint8) image.Rectangle {
	w, h := img.Rect.Dx(), img.Rect.Dy()
	minX, minY, maxX, maxY := w, h, -1, -1
	for y := 0; y < h; y++ {
		row := img.Pix[y*img.Stride:]
		for x := 0; x < w; x++ {
			if row[x*4+3] >= cutoff {
				minX, maxX = min(minX, x), max(maxX, x)
				minY, maxY = min(minY, y), max(maxY, y)
			}
		}
	}
	if maxX < 0 {
		return image.Rectangle{}
	}
	return image.Rect(minX, minY, maxX+1, maxY+1)
}

// islands returns the pixel counts of 4-connected opaque areas, largest first not guaranteed.
func islands(img *image.NRGBA, cutoff uint8) []int {
	w, h := img.Rect.Dx(), img.Rect.Dy()
	m := mask(img, cutoff)
	seen := make([]bool, len(m))
	var sizes []int
	stack := make([]int, 0, 1024)
	for start := range m {
		if !m[start] || seen[start] {
			continue
		}
		size := 0
		stack = append(stack[:0], start)
		seen[start] = true
		for len(stack) > 0 {
			p := stack[len(stack)-1]
			stack = stack[:len(stack)-1]
			size++
			x, y := p%w, p/w
			for _, q := range [4][2]int{{x - 1, y}, {x + 1, y}, {x, y - 1}, {x, y + 1}} {
				if q[0] < 0 || q[1] < 0 || q[0] >= w || q[1] >= h {
					continue
				}
				i := q[1]*w + q[0]
				if m[i] && !seen[i] {
					seen[i] = true
					stack = append(stack, i)
				}
			}
		}
		sizes = append(sizes, size)
	}
	return sizes
}

// strayPixels is the size of the biggest island other than the largest one.
func strayPixels(img *image.NRGBA, cutoff uint8) int {
	sizes := islands(img, cutoff)
	largest, second := 0, 0
	for _, s := range sizes {
		if s > largest {
			largest, second = s, largest
		} else if s > second {
			second = s
		}
	}
	return second
}

// foot is the point the figure stands on: the lowest opaque row, x = centre of the opaque pixels
// in the bottom 3 % of the figure.
func foot(img *image.NRGBA, cutoff uint8) (x, y float64, height int, ok bool) {
	b := opaqueBounds(img, cutoff)
	if b.Empty() {
		return 0, 0, 0, false
	}
	band := max(1, b.Dy()*3/100)
	sum, n := 0, 0
	for yy := b.Max.Y - band; yy < b.Max.Y; yy++ {
		row := img.Pix[yy*img.Stride:]
		for xx := b.Min.X; xx < b.Max.X; xx++ {
			if row[xx*4+3] >= cutoff {
				sum += xx
				n++
			}
		}
	}
	return float64(sum) / float64(n), float64(b.Max.Y), b.Dy(), true
}

// meanDiff is the mean absolute difference of all RGBA channels, 0..1, over the pixels that are opaque
// (alpha >= cutoff) in at least one of the images; a transparent background does not dilute it.
// Sizes must match.
func meanDiff(a, b *image.NRGBA, cutoff uint8) float64 {
	if a.Rect.Size() != b.Rect.Size() {
		return 1
	}
	var sum, n uint64
	for i := 0; i < len(a.Pix); i += 4 {
		if a.Pix[i+3] < cutoff && b.Pix[i+3] < cutoff {
			continue
		}
		for c := 0; c < 4; c++ {
			d := int(a.Pix[i+c]) - int(b.Pix[i+c])
			if d < 0 {
				d = -d
			}
			sum += uint64(d)
		}
		n += 4
	}
	if n == 0 {
		return 0
	}
	return float64(sum) / float64(n) / 255
}

// edgeDiff compares only a border strip of width px.
func edgeDiff(a, b *image.NRGBA, px int) float64 {
	if a.Rect.Size() != b.Rect.Size() {
		return 1
	}
	w, h := a.Rect.Dx(), a.Rect.Dy()
	var sum, n uint64
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			if x >= px && x < w-px && y >= px && y < h-px {
				continue
			}
			o := y*a.Stride + x*4
			for c := 0; c < 3; c++ {
				d := int(a.Pix[o+c]) - int(b.Pix[o+c])
				if d < 0 {
					d = -d
				}
				sum += uint64(d)
				n++
			}
		}
	}
	if n == 0 {
		return 0
	}
	return float64(sum) / float64(n) / 255
}

// scaleInto draws src (crop r) scaled to w×h with Catmull-Rom.
func scaleInto(src *image.NRGBA, r image.Rectangle, w, h int) *image.NRGBA {
	dst := image.NewNRGBA(image.Rect(0, 0, w, h))
	xdraw.CatmullRom.Scale(dst, dst.Rect, src, r, xdraw.Src, nil)
	return dst
}

func savePNG(path string, img image.Image) error {
	f, err := os.Create(path)
	if err != nil {
		return err
	}
	enc := png.Encoder{CompressionLevel: png.BestCompression}
	if err := enc.Encode(f, img); err != nil {
		f.Close()
		return err
	}
	return f.Close()
}

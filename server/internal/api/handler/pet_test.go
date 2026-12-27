package handler

import (
	"bytes"
	"image"
	"image/png"
	"io"
	"testing"
)

type testImage struct{ *bytes.Reader }

func (testImage) Close() error { return nil }

func TestValidateFileType(t *testing.T) {
	var pngImage bytes.Buffer
	if err := png.Encode(&pngImage, image.NewRGBA(image.Rect(0, 0, 4, 4))); err != nil {
		t.Fatal(err)
	}
	for _, tt := range []struct {
		name, ext string
		data      []byte
		want      bool
	}{
		{"valid", ".png", pngImage.Bytes(), true},
		{"mismatched extension", ".jpeg", pngImage.Bytes(), false},
		{"signature only", ".png", pngImage.Bytes()[:8], false},
		{"oversized dimensions", ".gif", []byte("GIF89a\xff\xff\xff\xff\x00\x00\x00"), false},
		{"empty", ".webp", nil, false},
	} {
		t.Run(tt.name, func(t *testing.T) {
			file := testImage{bytes.NewReader(tt.data)}
			if got := validateFileType(file, tt.ext); got != tt.want {
				t.Fatalf("got %t", got)
			}
			if pos, err := file.Seek(0, io.SeekCurrent); pos != 0 || err != nil {
				t.Fatal("file must be rewound before saving")
			}
		})
	}
}

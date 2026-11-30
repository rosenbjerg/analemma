package main

import (
	"bytes"
	"testing"
)

func TestGetVCPPacket(t *testing.T) {
	want := []byte{0x82, 0x01, 0x10, 0xAC}
	if got := getVCPPacket(vcpLuminance); !bytes.Equal(got, want) {
		t.Errorf("got % x, want % x", got, want)
	}
}

func TestSetVCPPacket(t *testing.T) {
	want := []byte{0x84, 0x03, 0x10, 0x00, 0x2A, 0x82}
	if got := setVCPPacket(vcpLuminance, 42); !bytes.Equal(got, want) {
		t.Errorf("got % x, want % x", got, want)
	}
}

func TestParseVCPReplyFromMonitor(t *testing.T) {
	reply := []byte{0x6e, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x08, 0xc8}
	current, maximum, err := parseVCPReply(vcpLuminance, reply)
	if err != nil {
		t.Fatal(err)
	}
	if current != 8 || maximum != 100 {
		t.Errorf("got current=%d maximum=%d, want 8 and 100", current, maximum)
	}
}

func TestParseVCPReplyRejects(t *testing.T) {
	valid := []byte{0x6e, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x08, 0xc8}
	tests := map[string]func([]byte) []byte{
		"short":        func(r []byte) []byte { return r[:10] },
		"bad checksum": func(r []byte) []byte { r[10] ^= 1; return r },
		"other code":   func(r []byte) []byte { r[4], r[10] = 0x12, r[10]^0x10^0x12; return r },
		"unsupported":  func(r []byte) []byte { r[3], r[10] = 0x01, r[10]^0x01; return r },
		"zero maximum": func(r []byte) []byte { r[7], r[10] = 0x00, r[10]^0x64; return r },
	}
	for name, corrupt := range tests {
		reply := corrupt(bytes.Clone(valid))
		if _, _, err := parseVCPReply(vcpLuminance, reply); err == nil {
			t.Errorf("%s: no error for % x", name, reply)
		}
	}
}

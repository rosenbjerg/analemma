package main

import "testing"

func TestBrightnessAt(t *testing.T) {
	s := schedule{4: 10, 10: 40, 22: 0}
	tests := []struct {
		hour, minute, want int
	}{
		{4, 0, 10},
		{7, 0, 25},
		{10, 0, 40},
		{16, 0, 20},
		{22, 0, 0},
		{23, 0, 1},
		{0, 0, 3},
		{3, 30, 9},
	}
	for _, tt := range tests {
		if got := s.brightnessAt(tt.hour, tt.minute); got != tt.want {
			t.Errorf("brightnessAt(%d, %d) = %d, want %d", tt.hour, tt.minute, got, tt.want)
		}
	}
}

func TestBrightnessAtWithOnePointIsConstant(t *testing.T) {
	s := schedule{12: 30}
	for hour := range 24 {
		if got := s.brightnessAt(hour, 0); got != 30 {
			t.Errorf("brightnessAt(%d, 0) = %d, want 30", hour, got)
		}
	}
}

func TestValidateRejects(t *testing.T) {
	for name, s := range map[string]schedule{
		"empty":            {},
		"negative hour":    {-1: 10},
		"hour 24":          {24: 10},
		"negative percent": {5: -1},
		"over 100 percent": {5: 101},
	} {
		if s.validate() == nil {
			t.Errorf("%s: no error", name)
		}
	}
}

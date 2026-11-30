package main

import "testing"

func TestStepTowardMovesOnePercentWithoutOvershooting(t *testing.T) {
	tests := []struct {
		current, target, maximum, want uint16
	}{
		{10, 20, 100, 11},
		{20, 10, 100, 19},
		{10, 12, 1000, 12},
		{12, 10, 1000, 10},
		{100, 0, 1000, 90},
		{5, 0, 1000, 0},
		{3, 4, 50, 4},
	}
	for _, tt := range tests {
		if got := stepToward(tt.current, tt.target, tt.maximum); got != tt.want {
			t.Errorf("stepToward(%d, %d, %d) = %d, want %d", tt.current, tt.target, tt.maximum, got, tt.want)
		}
	}
}

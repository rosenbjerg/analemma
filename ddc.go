package main

import (
	"fmt"
	"time"
)

const (
	vcpLuminance = 0x10

	ddcAttempts       = 3
	ddcReplyLength    = 11
	ddcHostAddress    = 0x51
	ddcReplyAddress   = 0x50
	ddcDisplayAddress = 0x6E
)

func getVCPPacket(code byte) []byte {
	return withChecksum([]byte{0x82, 0x01, code})
}

func setVCPPacket(code byte, value uint16) []byte {
	return withChecksum([]byte{0x84, 0x03, code, byte(value >> 8), byte(value)})
}

func withChecksum(packet []byte) []byte {
	return append(packet, xor(ddcDisplayAddress^ddcHostAddress, packet))
}

func xor(seed byte, data []byte) byte {
	for _, b := range data {
		seed ^= b
	}
	return seed
}

func parseVCPReply(code byte, reply []byte) (current, maximum uint16, err error) {
	if len(reply) != ddcReplyLength {
		return 0, 0, fmt.Errorf("DDC reply has %d bytes, want %d", len(reply), ddcReplyLength)
	}
	if xor(ddcReplyAddress, reply[:ddcReplyLength-1]) != reply[ddcReplyLength-1] {
		return 0, 0, fmt.Errorf("DDC reply has a bad checksum: % x", reply)
	}
	if reply[2] != 0x02 || reply[4] != code {
		return 0, 0, fmt.Errorf("unexpected DDC reply: % x", reply)
	}
	if reply[3] != 0 {
		return 0, 0, fmt.Errorf("display does not support VCP code %#02x", code)
	}
	maximum = uint16(reply[6])<<8 | uint16(reply[7])
	if maximum == 0 {
		return 0, 0, fmt.Errorf("display reports a maximum of 0 for VCP code %#02x", code)
	}
	current = uint16(reply[8])<<8 | uint16(reply[9])
	return current, maximum, nil
}

func (d *ddcDisplay) getVCP(code byte) (current, maximum uint16, err error) {
	for attempt := range ddcAttempts {
		if attempt > 0 {
			time.Sleep(20 * time.Millisecond)
		}
		if current, maximum, err = d.requestVCP(code); err == nil {
			return current, maximum, nil
		}
	}
	return 0, 0, err
}

func (d *ddcDisplay) requestVCP(code byte) (current, maximum uint16, err error) {
	if err := d.send(getVCPPacket(code)); err != nil {
		return 0, 0, err
	}
	time.Sleep(50 * time.Millisecond)
	reply, err := d.readI2C(ddcReplyLength)
	if err != nil {
		return 0, 0, err
	}
	return parseVCPReply(code, reply)
}

func (d *ddcDisplay) setVCP(code byte, value uint16) error {
	return d.send(setVCPPacket(code, value))
}

func (d *ddcDisplay) send(packet []byte) error {
	for range 2 {
		time.Sleep(10 * time.Millisecond)
		if err := d.writeI2C(packet); err != nil {
			return err
		}
	}
	return nil
}

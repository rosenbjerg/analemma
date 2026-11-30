package main

/*
#cgo LDFLAGS: -framework IOKit -framework CoreFoundation -framework CoreGraphics -framework ColorSync
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <IOKit/IOKitLib.h>
#include <CoreGraphics/CoreGraphics.h>
#include <ColorSync/ColorSync.h>

typedef CFTypeRef IOAVServiceRef;
extern IOAVServiceRef IOAVServiceCreateWithService(CFAllocatorRef allocator, io_service_t service);
extern IOReturn IOAVServiceReadI2C(IOAVServiceRef service, uint32_t chipAddress, uint32_t offset, void *outputBuffer, uint32_t outputBufferSize);
extern IOReturn IOAVServiceWriteI2C(IOAVServiceRef service, uint32_t chipAddress, uint32_t dataAddress, void *inputBuffer, uint32_t inputBufferSize);

enum {
	openOK,
	openNoDisplay,
	openNoFramebuffer,
	openNoAVService,
	openCreateFailed,
};

static bool findDisplay(const char *uuid, uint32_t *vendor, uint32_t *model, uint32_t *serial) {
	CGDirectDisplayID ids[32];
	uint32_t count = 0;
	if (CGGetOnlineDisplayList(32, ids, &count) != kCGErrorSuccess) return false;

	CFStringRef wanted = CFStringCreateWithCString(kCFAllocatorDefault, uuid, kCFStringEncodingUTF8);
	bool found = false;
	for (uint32_t i = 0; i < count && !found; i++) {
		CFUUIDRef displayUUID = CGDisplayCreateUUIDFromDisplayID(ids[i]);
		if (!displayUUID) continue;
		CFStringRef str = CFUUIDCreateString(kCFAllocatorDefault, displayUUID);
		CFRelease(displayUUID);
		found = CFStringCompare(str, wanted, kCFCompareCaseInsensitive) == kCFCompareEqualTo;
		CFRelease(str);
		if (found) {
			*vendor = CGDisplayVendorNumber(ids[i]);
			*model = CGDisplayModelNumber(ids[i]);
			*serial = CGDisplaySerialNumber(ids[i]);
		}
	}
	CFRelease(wanted);
	return found;
}

static int64_t numberIn(CFDictionaryRef dict, CFStringRef key) {
	CFTypeRef value = CFDictionaryGetValue(dict, key);
	int64_t number = -1;
	if (value && CFGetTypeID(value) == CFNumberGetTypeID()) CFNumberGetValue(value, kCFNumberSInt64Type, &number);
	return number;
}

static bool parentName(io_registry_entry_t entry, io_name_t name) {
	io_registry_entry_t parent;
	if (IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent) != KERN_SUCCESS) return false;
	bool ok = IORegistryEntryGetName(parent, name) == KERN_SUCCESS;
	IOObjectRelease(parent);
	return ok;
}

static bool matchesProduct(io_service_t framebuffer, uint32_t vendor, uint32_t model, uint32_t serial) {
	CFTypeRef attributes = IORegistryEntryCreateCFProperty(framebuffer, CFSTR("DisplayAttributes"), kCFAllocatorDefault, 0);
	if (!attributes) return false;
	bool matches = false;
	if (CFGetTypeID(attributes) == CFDictionaryGetTypeID()) {
		CFTypeRef product = CFDictionaryGetValue(attributes, CFSTR("ProductAttributes"));
		matches = product && CFGetTypeID(product) == CFDictionaryGetTypeID()
			&& numberIn(product, CFSTR("LegacyManufacturerID")) == vendor
			&& numberIn(product, CFSTR("ProductID")) == model
			&& numberIn(product, CFSTR("SerialNumber")) == serial;
	}
	CFRelease(attributes);
	return matches;
}

static bool findFramebufferName(uint32_t vendor, uint32_t model, uint32_t serial, io_name_t name) {
	io_iterator_t iterator;
	if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOMobileFramebufferShim"), &iterator) != KERN_SUCCESS) return false;
	bool found = false;
	io_service_t framebuffer;
	while (!found && (framebuffer = IOIteratorNext(iterator))) {
		if (matchesProduct(framebuffer, vendor, model, serial) && parentName(framebuffer, name)) {
			name[strcspn(name, "@")] = 0;
			found = true;
		}
		IOObjectRelease(framebuffer);
	}
	IOObjectRelease(iterator);
	return found;
}

static io_service_t findAVService(const char *framebufferName) {
	io_iterator_t iterator;
	if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) != KERN_SUCCESS) return 0;
	size_t length = strlen(framebufferName);
	io_service_t service, found = 0;
	while (!found && (service = IOIteratorNext(iterator))) {
		io_name_t name;
		if (parentName(service, name) && strncmp(name, framebufferName, length) == 0 && name[length] == ':') {
			found = service;
		} else {
			IOObjectRelease(service);
		}
	}
	IOObjectRelease(iterator);
	return found;
}

static int openAVService(const char *uuid, IOAVServiceRef *out) {
	uint32_t vendor, model, serial;
	if (!findDisplay(uuid, &vendor, &model, &serial)) return openNoDisplay;
	io_name_t framebufferName;
	if (!findFramebufferName(vendor, model, serial, framebufferName)) return openNoFramebuffer;
	io_service_t service = findAVService(framebufferName);
	if (!service) return openNoAVService;
	*out = IOAVServiceCreateWithService(kCFAllocatorDefault, service);
	IOObjectRelease(service);
	return *out ? openOK : openCreateFailed;
}
*/
import "C"

import (
	"errors"
	"fmt"
	"unsafe"
)

const ddcChipAddress = 0x37

type ddcDisplay struct {
	service C.IOAVServiceRef
}

func openDDCDisplay(uuid string) (*ddcDisplay, error) {
	cuuid := C.CString(uuid)
	defer C.free(unsafe.Pointer(cuuid))

	var service C.IOAVServiceRef
	switch C.openAVService(cuuid, &service) {
	case C.openOK:
		return &ddcDisplay{service}, nil
	case C.openNoDisplay:
		return nil, errors.New("display is not connected")
	case C.openNoFramebuffer:
		return nil, errors.New("no framebuffer matches the display")
	case C.openNoAVService:
		return nil, errors.New("display has no DDC service")
	default:
		return nil, errors.New("cannot open the display's DDC service")
	}
}

func (d *ddcDisplay) Close() {
	C.CFRelease(C.CFTypeRef(d.service))
}

func (d *ddcDisplay) writeI2C(data []byte) error {
	if r := C.IOAVServiceWriteI2C(d.service, ddcChipAddress, ddcHostAddress, unsafe.Pointer(&data[0]), C.uint32_t(len(data))); r != C.kIOReturnSuccess {
		return fmt.Errorf("DDC write failed: %#x", uint32(r))
	}
	return nil
}

func (d *ddcDisplay) readI2C(length int) ([]byte, error) {
	data := make([]byte, length)
	if r := C.IOAVServiceReadI2C(d.service, ddcChipAddress, ddcHostAddress, unsafe.Pointer(&data[0]), C.uint32_t(length)); r != C.kIOReturnSuccess {
		return nil, fmt.Errorf("DDC read failed: %#x", uint32(r))
	}
	return data, nil
}

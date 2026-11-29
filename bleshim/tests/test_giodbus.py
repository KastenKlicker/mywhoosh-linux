"""GIO D-Bus marshalling used by BlueZ and Avahi, independent of hardware."""
import unittest
from unittest.mock import Mock

import gi

gi.require_version("Gio", "2.0")
from gi.repository import GLib

import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location("blehelper", Path(__file__).resolve().parents[1] / "blehelper.py")
helper = importlib.util.module_from_spec(spec)
spec.loader.exec_module(helper)


class GioDBusTests(unittest.TestCase):
    def setUp(self):
        self.bus = helper.SystemBus.__new__(helper.SystemBus)
        self.bus.connection = Mock()

    def test_bluez_discovery_filter_uses_variant_dictionary(self):
        self.bus.connection.call_sync.return_value = None
        adapter = helper.Interface(self.bus.get_object(helper.BLUEZ, "/org/bluez/hci0"),
                                   helper.ADAPTER_IFACE)
        adapter.SetDiscoveryFilter({"Transport": "le", "DuplicateData": True})

        params = self.bus.connection.call_sync.call_args.args[4]
        self.assertEqual(params.get_type_string(), "(a{sv})")
        options = params.unpack()[0]
        self.assertEqual(options, {"Transport": "le", "DuplicateData": True})
        entries = params.get_child_value(0)
        values = {
            entry.get_child_value(0).get_string():
                entry.get_child_value(1).get_variant()
            for entry in (entries.get_child_value(i) for i in range(entries.n_children()))
        }
        self.assertEqual(values["Transport"].get_type_string(), "s")
        self.assertEqual(values["DuplicateData"].get_type_string(), "b")

    def test_bluez_write_value_uses_byte_array_and_string_option(self):
        self.bus.connection.call_sync.return_value = None
        characteristic = helper.Interface(
            self.bus.get_object(helper.BLUEZ, "/characteristic"),
            helper.CHAR_IFACE)
        characteristic.WriteValue([0x00, 0x01], {"type": "request"})

        params = self.bus.connection.call_sync.call_args.args[4]
        self.assertEqual(params.get_type_string(), "(aya{sv})")
        self.assertEqual(params.unpack(), ([0, 1], {"type": "request"}))
        options = params.get_child_value(1)
        type_value = options.get_child_value(0).get_child_value(1).get_variant()
        self.assertEqual(type_value.get_type_string(), "s")
        self.assertEqual(type_value.get_string(), "request")

    def test_get_managed_objects_unpacks_variant_values(self):
        tree = {"/org/bluez/hci0": {
            helper.ADAPTER_IFACE: {"Powered": GLib.Variant("b", True)}}}
        self.bus.connection.call_sync.return_value = GLib.Variant(
            "(a{oa{sa{sv}}})", (tree,))
        result = self.bus.call_sync(helper.BLUEZ, "/", helper.OM_IFACE,
                                    "GetManagedObjects", None)
        self.assertTrue(result["/org/bluez/hci0"][helper.ADAPTER_IFACE]["Powered"])

    def test_properties_set_wraps_value_as_variant(self):
        self.bus.connection.call_sync.return_value = None
        props = helper.Interface(self.bus.get_object(helper.BLUEZ, "/device"),
                                 helper.PROPS_IFACE)
        props.Set(helper.DEVICE_IFACE, "Trusted", True)

        params = self.bus.connection.call_sync.call_args.args[4]
        self.assertEqual(params.get_type_string(), "(ssv)")
        self.assertEqual(params.unpack(), (helper.DEVICE_IFACE, "Trusted", True))

    def test_signal_receiver_passes_unpacked_args_and_path(self):
        received = []
        self.bus.add_signal_receiver(
            lambda *args, **kwargs: received.append((args, kwargs)),
            helper.PROPS_IFACE, "PropertiesChanged", "path")
        callback = self.bus.connection.signal_subscribe.call_args.args[6]
        parameters = GLib.Variant(
            "(sa{sv}as)",
            (helper.DEVICE_IFACE, {"Connected": GLib.Variant("b", True)}, []))
        callback(None, None, "/org/bluez/hci0/dev_test", helper.PROPS_IFACE,
                 "PropertiesChanged", parameters, None)

        self.assertEqual(received, [((
            helper.DEVICE_IFACE, {"Connected": True}, []),
            {"path": "/org/bluez/hci0/dev_test"})])

    def test_avahi_resolution_uses_expected_argument_signature(self):
        interface = helper.Interface(
            self.bus.get_object(helper.Zeroconf.AVAHI, "/"),
            helper.Zeroconf.SERVER_IFACE)
        reply = []
        self.bus.connection.call = Mock()
        interface.ResolveService(
            2, 0, "BikeControl", "_openbikecontrol._tcp", "local", 0, 0,
            reply_handler=lambda *args: reply.extend(args),
            error_handler=self.fail)

        args = self.bus.connection.call.call_args.args
        self.assertEqual(args[2:4], (helper.Zeroconf.SERVER_IFACE, "ResolveService"))
        self.assertEqual(args[4].get_type_string(), "(iisssiu)")

        self.bus.connection.call_finish.return_value = GLib.Variant("(s)", ("ready",))
        args[9](self.bus.connection, object(), args[10])
        self.assertEqual(reply, ["ready"])


if __name__ == "__main__":
    unittest.main()

// sfsim-gps: a simulated GPS for the Sailfish simulator.
//
// A Geoclue 0.12 position provider (session bus) that Sailfish's geoclue-master offers to
// apps (QtPositioning / PositionSource) like a real GPS fix. The position is read from
// /run/sailfish-sim/location ("LAT LON [ALT]"), which `sfsim location` writes; without
// it the phone is in central London.
//
// SPDX-License-Identifier: Apache-2.0
#include <gio/gio.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

#define NAME "org.freedesktop.Geoclue.Providers.Sfsim"
#define PATH "/org/freedesktop/Geoclue/Providers/Sfsim"
#define FILE_PATH "/run/sailfish-sim/location"

enum { LAT = 1, LON = 2, ALT = 4 };
enum { STATUS_AVAILABLE = 3, LEVEL_DETAILED = 6 };

static const gchar xml[] =
    "<node>"
    " <interface name='org.freedesktop.Geoclue'>"
    "  <method name='GetProviderInfo'><arg type='s' direction='out'/><arg type='s' direction='out'/></method>"
    "  <method name='GetStatus'><arg type='i' direction='out'/></method>"
    "  <method name='SetOptions'><arg type='a{sv}' direction='in'/></method>"
    "  <method name='AddReference'/>"
    "  <method name='RemoveReference'/>"
    "  <signal name='StatusChanged'><arg type='i'/></signal>"
    " </interface>"
    " <interface name='org.freedesktop.Geoclue.Position'>"
    "  <method name='GetPosition'>"
    "   <arg type='i' direction='out'/><arg type='i' direction='out'/><arg type='d' direction='out'/>"
    "   <arg type='d' direction='out'/><arg type='d' direction='out'/><arg type='(idd)' direction='out'/>"
    "  </method>"
    "  <signal name='PositionChanged'><arg type='i'/><arg type='i'/><arg type='d'/><arg type='d'/><arg type='d'/><arg type='(idd)'/></signal>"
    " </interface>"
    " <interface name='org.freedesktop.Geoclue.Velocity'>"
    "  <method name='GetVelocity'>"
    "   <arg type='i' direction='out'/><arg type='i' direction='out'/><arg type='d' direction='out'/>"
    "   <arg type='d' direction='out'/><arg type='d' direction='out'/>"
    "  </method>"
    "  <signal name='VelocityChanged'><arg type='i'/><arg type='i'/><arg type='d'/><arg type='d'/><arg type='d'/></signal>"
    " </interface>"
    "</node>";

static GDBusConnection *bus;
static double lat = 51.5080, lon = -0.1281, alt = 20.0;   // Trafalgar Square
static double speed = 0, heading = 0;
static int have_alt = 1;
static time_t stamp;

static GVariant *position(void) {
    return g_variant_new("(iiddd(idd))", LAT | LON | (have_alt ? ALT : 0), (gint32)stamp, lat, lon, alt,
                         LEVEL_DETAILED, 5.0, 10.0);
}

static GVariant *velocity(void) {
    // fields: speed 1, direction 2, climb 4
    return g_variant_new("(iiddd)", 1 | 2, (gint32)stamp, speed, heading, 0.0);
}

static void call(GDBusConnection *c, const gchar *sender, const gchar *path, const gchar *iface,
                 const gchar *method, GVariant *params, GDBusMethodInvocation *inv, gpointer data) {
    (void)c; (void)sender; (void)path; (void)iface; (void)params; (void)data;
    if (!g_strcmp0(method, "GetProviderInfo"))
        g_dbus_method_invocation_return_value(inv, g_variant_new("(ss)", "Sfsim", "Simulated GPS (sfsim location)"));
    else if (!g_strcmp0(method, "GetStatus"))
        g_dbus_method_invocation_return_value(inv, g_variant_new("(i)", STATUS_AVAILABLE));
    else if (!g_strcmp0(method, "GetPosition"))
        g_dbus_method_invocation_return_value(inv, position());
    else if (!g_strcmp0(method, "GetVelocity"))
        g_dbus_method_invocation_return_value(inv, velocity());
    else // SetOptions, AddReference, RemoveReference
        g_dbus_method_invocation_return_value(inv, NULL);
}

static const GDBusInterfaceVTable vtable = {call, NULL, NULL, {0}};

static double rad(double d) { return d * G_PI / 180.0; }

// Read the requested position; returns TRUE if it moved
static gboolean read_file(void) {
    FILE *f = fopen(FILE_PATH, "r");
    if (!f) return FALSE;
    double a = 0, b = 0, c = 0;
    int n = fscanf(f, "%lf %lf %lf", &a, &b, &c);
    fclose(f);
    if (n < 2 || a < -90 || a > 90 || b < -180 || b > 180) return FALSE;
    if (a == lat && b == lon && (n < 3 || c == alt)) return FALSE;
    // speed and heading from the previous fix, so navigation and fitness apps see movement
    time_t now = time(NULL);
    double dlat = rad(a - lat), dlon = rad(b - lon);
    double h = sin(dlat / 2) * sin(dlat / 2) + cos(rad(lat)) * cos(rad(a)) * sin(dlon / 2) * sin(dlon / 2);
    double dist = 2 * 6371000.0 * atan2(sqrt(h), sqrt(1 - h));
    double dt = difftime(now, stamp);
    speed = dt > 0 && dt < 30 ? dist / dt : 0;
    heading = fmod(atan2(sin(dlon) * cos(rad(a)), cos(rad(lat)) * sin(rad(a)) - sin(rad(lat)) * cos(rad(a)) * cos(dlon)) * 180 / G_PI + 360, 360);
    lat = a; lon = b;
    if (n >= 3) { alt = c; have_alt = 1; }
    return TRUE;
}

static gboolean tick(gpointer data) {
    (void)data;
    // like a GPS: a fix every second (cheap when nobody listens)
    gboolean moved = read_file();
    stamp = time(NULL);
    if (!moved) speed = 0;
    if (bus) {
        g_dbus_connection_emit_signal(bus, NULL, PATH, "org.freedesktop.Geoclue.Position", "PositionChanged", position(), NULL);
        g_dbus_connection_emit_signal(bus, NULL, PATH, "org.freedesktop.Geoclue.Velocity", "VelocityChanged", velocity(), NULL);
    }
    return G_SOURCE_CONTINUE;
}

static void acquired(GDBusConnection *c, const gchar *name, gpointer data) {
    (void)name;
    GDBusNodeInfo *info = data;
    bus = c;
    for (int i = 0; info->interfaces[i]; i++)
        g_dbus_connection_register_object(c, PATH, info->interfaces[i], &vtable, NULL, NULL, NULL);
}

int main(void) {
    GDBusNodeInfo *info = g_dbus_node_info_new_for_xml(xml, NULL);
    stamp = time(NULL);
    read_file();
    g_bus_own_name(G_BUS_TYPE_SESSION, NAME, G_BUS_NAME_OWNER_FLAGS_NONE, acquired, NULL, NULL, info, NULL);
    g_timeout_add_seconds(1, tick, NULL);
    g_main_loop_run(g_main_loop_new(NULL, FALSE));
    return 0;
}

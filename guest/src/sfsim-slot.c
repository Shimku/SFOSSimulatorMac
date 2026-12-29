// sfsim-slot: makes the simulated modem (ofono's phonesim driver, /phonesim) a SIM slot of
// Sailfish's slot manager. Without a slot, org.nemomobile.ofono.ModemManager lists no modems,
// so Messages says the SIM does not support SMS and Settings shows no SIM card, although
// calls work. Phones get their slots from the ril/binder drivers; this is the same for
// phonesim. An external ofono plugin, loaded from /usr/lib64/ofono/plugins.
//
// SPDX-License-Identifier: Apache-2.0
#define OFONO_API_SUBJECT_TO_CHANGE
#include <glib.h>
#include <ofono/plugin.h>
#include <ofono/slot.h>
#include <ofono/watch.h>
#include <ofono/sim.h>
#include <ofono/radio-settings.h>
#include <ofono/log.h>

#define MODEM_PATH "/phonesim"
#define IMEI "352099001761481"   /* what phonesim answers to AT+CGSN (its patched GSN) */

struct ofono_slot_driver_data {
	struct ofono_slot_manager *manager;
	struct ofono_slot *slot;
	struct ofono_watch *watch;
	unsigned long watch_id[3];
};

static struct ofono_slot_driver_reg *sfsim_reg;

/* The slot follows the SIM in phonesim, so taking it out there shows here too */
static enum ofono_slot_sim_presence sfsim_presence(struct ofono_watch *w)
{
	if (!w->modem || !w->sim)
		return OFONO_SLOT_SIM_UNKNOWN;
	return ofono_sim_get_state(w->sim) == OFONO_SIM_STATE_NOT_PRESENT ?
		OFONO_SLOT_SIM_ABSENT : OFONO_SLOT_SIM_PRESENT;
}

static void sfsim_update(struct ofono_watch *w, void *data)
{
	struct ofono_slot_driver_data *d = data;
	enum ofono_slot_sim_presence p = sfsim_presence(w);

	/* keep the last known state while the modem restarts */
	if (d->slot && p != OFONO_SLOT_SIM_UNKNOWN)
		ofono_slot_set_sim_presence(d->slot, p);
}

static struct ofono_slot_driver_data *sfsim_init(struct ofono_slot_manager *m)
{
	struct ofono_slot_driver_data *d = g_new0(struct ofono_slot_driver_data, 1);

	d->manager = ofono_slot_manager_ref(m);
	return d;
}

static unsigned int sfsim_start(struct ofono_slot_driver_data *d)
{
	d->watch = ofono_watch_new(MODEM_PATH);
	d->slot = ofono_slot_add(d->manager, MODEM_PATH,
		OFONO_RADIO_ACCESS_MODE_GSM | OFONO_RADIO_ACCESS_MODE_UMTS |
		OFONO_RADIO_ACCESS_MODE_LTE, IMEI, "01",
		OFONO_SLOT_SIM_PRESENT, OFONO_SLOT_NO_FLAGS);
	d->watch_id[0] = ofono_watch_add_modem_changed_handler(d->watch, sfsim_update, d);
	d->watch_id[1] = ofono_watch_add_sim_changed_handler(d->watch, sfsim_update, d);
	d->watch_id[2] = ofono_watch_add_sim_state_changed_handler(d->watch, sfsim_update, d);
	sfsim_update(d->watch, d);
	return 0;   /* started, nothing pending */
}

static void sfsim_cleanup(struct ofono_slot_driver_data *d)
{
	ofono_watch_remove_all_handlers(d->watch, d->watch_id);
	ofono_watch_unref(d->watch);
	ofono_slot_unref(d->slot);
	ofono_slot_manager_unref(d->manager);
	g_free(d);
}

static int sfsim_slot_init(void)
{
	static const struct ofono_slot_driver driver = {
		.name = "sfsim",
		.api_version = OFONO_SLOT_API_VERSION,
		.init = sfsim_init,
		.start = sfsim_start,
		.cleanup = sfsim_cleanup,
	};

	sfsim_reg = ofono_slot_driver_register(&driver);
	return sfsim_reg ? 0 : -1;
}

static void sfsim_slot_exit(void)
{
	ofono_slot_driver_unregister(sfsim_reg);
	sfsim_reg = NULL;
}

OFONO_PLUGIN_DEFINE(sfsim_slot, "Simulator: phonesim modem as a SIM slot", OFONO_VERSION,
	OFONO_PLUGIN_PRIORITY_DEFAULT, sfsim_slot_init, sfsim_slot_exit)

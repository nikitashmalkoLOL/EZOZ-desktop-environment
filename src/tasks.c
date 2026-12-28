/* Список окон через протокол wlr-foreign-toplevel-management */
#include <gdk/wayland/gdkwayland.h>
#include <string.h>
#include "tasks.h"
#include "toplevel-client.h"

typedef struct {
  struct zwlr_foreign_toplevel_handle_v1 *handle;
  guint id;
  char *app_id, *title;
  gboolean active;
} Task;

static GHashTable *tasks;
static TasksFunc callback;
static gpointer user_data;
static guint next_id = 1;

static void on_title (void *d, struct zwlr_foreign_toplevel_handle_v1 *h, const char *v)
{ Task *t = d; g_free (t->title); t->title = g_strdup (v); }
static void on_app_id (void *d, struct zwlr_foreign_toplevel_handle_v1 *h, const char *v)
{ Task *t = d; g_free (t->app_id); t->app_id = g_strdup (v); }
static void on_output (void *d, struct zwlr_foreign_toplevel_handle_v1 *h, struct wl_output *o) {}
static void on_state (void *d, struct zwlr_foreign_toplevel_handle_v1 *h, struct wl_array *a)
{
  Task *t = d;
  uint32_t *s = a->data;
  t->active = FALSE;
  for (size_t i = 0; i < a->size / sizeof *s; i++)
    if (s[i] == ZWLR_FOREIGN_TOPLEVEL_HANDLE_V1_STATE_ACTIVATED) t->active = TRUE;
}
static void on_done (void *d, struct zwlr_foreign_toplevel_handle_v1 *h)
{ Task *t = d; callback (t->id, t->app_id, t->title, t->active, FALSE, user_data); }
static void on_closed (void *d, struct zwlr_foreign_toplevel_handle_v1 *h)
{
  Task *t = d;
  callback (t->id, t->app_id, t->title, FALSE, TRUE, user_data);
  g_hash_table_remove (tasks, GUINT_TO_POINTER (t->id));
  zwlr_foreign_toplevel_handle_v1_destroy (h);
  g_free (t->app_id); g_free (t->title); g_free (t);
}
static void on_parent (void *d, struct zwlr_foreign_toplevel_handle_v1 *h,
                       struct zwlr_foreign_toplevel_handle_v1 *p) {}
static const struct zwlr_foreign_toplevel_handle_v1_listener handle_listener = {
  on_title, on_app_id, on_output, on_output, on_state, on_done, on_closed, on_parent
};

static void on_toplevel (void *d, struct zwlr_foreign_toplevel_manager_v1 *m,
                         struct zwlr_foreign_toplevel_handle_v1 *h)
{
  Task *t = g_new0 (Task, 1);
  t->handle = h; t->id = next_id++;
  t->app_id = g_strdup (""); t->title = g_strdup ("");
  g_hash_table_insert (tasks, GUINT_TO_POINTER (t->id), t);
  zwlr_foreign_toplevel_handle_v1_add_listener (h, &handle_listener, t);
}
static void on_finished (void *d, struct zwlr_foreign_toplevel_manager_v1 *m) {}
static const struct zwlr_foreign_toplevel_manager_v1_listener manager_listener = {
  on_toplevel, on_finished
};

static void on_global (void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t ver)
{
  if (strcmp (iface, zwlr_foreign_toplevel_manager_v1_interface.name)) return;
  struct zwlr_foreign_toplevel_manager_v1 *m = wl_registry_bind (r, name,
      &zwlr_foreign_toplevel_manager_v1_interface, MIN (ver, 3));
  zwlr_foreign_toplevel_manager_v1_add_listener (m, &manager_listener, NULL);
}
static void on_global_remove (void *d, struct wl_registry *r, uint32_t name) {}
static const struct wl_registry_listener registry_listener = { on_global, on_global_remove };

void tasks_init (TasksFunc func, gpointer data)
{
  callback = func; user_data = data;
  tasks = g_hash_table_new (NULL, NULL);
  struct wl_display *dpy = gdk_wayland_display_get_wl_display (gdk_display_get_default ());
  wl_registry_add_listener (wl_display_get_registry (dpy), &registry_listener, NULL);
  wl_display_flush (dpy);
}

void tasks_click (guint id)
{
  Task *t = g_hash_table_lookup (tasks, GUINT_TO_POINTER (id));
  if (!t) return;
  GdkDisplay *gdk = gdk_display_get_default ();
  if (t->active)
    zwlr_foreign_toplevel_handle_v1_set_minimized (t->handle);
  else {
    zwlr_foreign_toplevel_handle_v1_unset_minimized (t->handle);
    zwlr_foreign_toplevel_handle_v1_activate (t->handle,
        gdk_wayland_seat_get_wl_seat (gdk_display_get_default_seat (gdk)));
  }
  wl_display_flush (gdk_wayland_display_get_wl_display (gdk));
}

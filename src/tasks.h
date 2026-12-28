#pragma once
#include <glib.h>
typedef void (*TasksFunc) (guint id, const char *app_id, const char *title,
                           gboolean active, gboolean closed, gpointer data);
void tasks_init (TasksFunc func, gpointer data);
void tasks_click (guint id);

[CCode (cheader_filename = "tasks.h")]
namespace Tasks {
    [CCode (cname = "TasksFunc", instance_pos = -1)]
    public delegate void Func (uint id, string app_id, string title, bool active, bool closed);
    [CCode (cname = "tasks_init")]
    public void init (Func func);
    [CCode (cname = "tasks_click")]
    public void click (uint id);
}

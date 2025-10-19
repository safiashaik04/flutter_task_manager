import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

enum Priority { low, medium, high }

int _priorityOrder(Priority p) {
  switch (p) {
    case Priority.high:
      return 2;
    case Priority.medium:
      return 1;
    case Priority.low:
    default:
      return 0;
  }
}

@HiveType(typeId: 0)
class Task extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String name;

  @HiveField(2)
  bool completed;

  @HiveField(3)
  Priority priority;

  Task({
    required this.id,
    required this.name,
    this.completed = false,
    this.priority = Priority.medium,
  });

  Task copyWith({
    String? id,
    String? name,
    bool? completed,
    Priority? priority,
  }) {
    return Task(
      id: id ?? this.id,
      name: name ?? this.name,
      completed: completed ?? this.completed,
      priority: priority ?? this.priority,
    );
  }
}

/// Manual TypeAdapter for Task
class TaskAdapter extends TypeAdapter<Task> {
  @override
  final int typeId = 0;

  @override
  Task read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final Map<int, dynamic> fields = {};
    for (var i = 0; i < numOfFields; i++) {
      final key = reader.readByte();
      final value = reader.read();
      fields[key] = value;
    }
    return Task(
      id: fields[0] as String,
      name: fields[1] as String,
      completed: fields[2] as bool,
      priority: Priority.values[fields[3] as int],
    );
  }

  @override
  void write(BinaryWriter writer, Task obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.completed)
      ..writeByte(3)
      ..write(obj.priority.index);
  }
}

// -----------------------------
// APP
// -----------------------------
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive
  await Hive.initFlutter();
  Hive.registerAdapter(TaskAdapter());

  // Open boxes
  await Hive.openBox('settings'); // for theme etc
  await Hive.openBox<Task>('tasksBox'); // for tasks

  runApp(TaskApp());
}

class TaskApp extends StatefulWidget {
  @override
  State<TaskApp> createState() => _TaskAppState();
}

class _TaskAppState extends State<TaskApp> {
  late Box settingsBox;

  @override
  void initState() {
    super.initState();
    settingsBox = Hive.box('settings');
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = settingsBox.get('isDarkMode', defaultValue: false);

    return ValueListenableBuilder(
      valueListenable: settingsBox.listenable(),
      builder: (context, Box box, _) {
        final bool dark = box.get('isDarkMode', defaultValue: false);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Task Manager',
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          theme: ThemeData.light().copyWith(
            primaryColor: Colors.deepPurple,
            useMaterial3: true,
          ),
          darkTheme: ThemeData.dark().copyWith(
            primaryColor: Colors.deepPurple,
            useMaterial3: true,
          ),
          home: TaskListScreen(onToggleTheme: _toggleTheme),
        );
      },
    );
  }

  void _toggleTheme() {
    final current = settingsBox.get('isDarkMode', defaultValue: false) as bool;
    settingsBox.put('isDarkMode', !current);
  }
}

// -----------------------------
// TASK LIST SCREEN (Stateful)
// -----------------------------
class TaskListScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  TaskListScreen({required this.onToggleTheme});

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  final _taskController = TextEditingController();
  Priority _selectedPriority = Priority.medium;
  final Box<Task> tasksBox = Hive.box<Task>('tasksBox');

  List<Task> get _tasks {
    // Read all tasks from the box and sort them by priority (high -> low) and then by completion (incomplete first)
    final tasks = tasksBox.values.toList();
    tasks.sort((a, b) {
      final pOrder =
          _priorityOrder(b.priority).compareTo(_priorityOrder(a.priority));
      if (pOrder != 0) return pOrder;
      // incomplete first
      if (a.completed != b.completed) {
        return (a.completed ? 1 : 0).compareTo(b.completed ? 1 : 0);
      }
      return 0;
    });
    return tasks;
  }

  @override
  void dispose() {
    _taskController.dispose();
    super.dispose();
  }

  void _addTask() {
    final name = _taskController.text.trim();
    if (name.isEmpty) return;

    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final task =
        Task(id: id, name: name, completed: false, priority: _selectedPriority);

    setState(() {
      tasksBox.put(task.id, task);
      _taskController.clear();
      _selectedPriority = Priority.medium;
    });
  }

  void _toggleComplete(Task task) {
    final updated = task.copyWith(completed: !task.completed);
    setState(() {
      tasksBox.put(task.id, updated);
    });
  }

  void _deleteTask(Task task) {
    setState(() {
      tasksBox.delete(task.id);
    });
  }

  void _changePriority(Task task, Priority newPriority) {
    final updated = task.copyWith(priority: newPriority);
    setState(() {
      tasksBox.put(task.id, updated);
    });
  }

  void _editTaskName(Task task) async {
    final TextEditingController editController =
        TextEditingController(text: task.name);
    final result = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Task'),
        content: TextField(
          controller: editController,
          autofocus: true,
          decoration: InputDecoration(hintText: 'Task name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, editController.text.trim()),
            child: Text('Save'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      final updated = task.copyWith(name: result);
      setState(() {
        tasksBox.put(task.id, updated);
      });
    }
  }

  Color _priorityColor(Priority p) {
    switch (p) {
      case Priority.high:
        return Colors.redAccent;
      case Priority.medium:
        return Colors.orangeAccent;
      case Priority.low:
      default:
        return Colors.green;
    }
  }

  String _priorityLabel(Priority p) {
    switch (p) {
      case Priority.high:
        return 'High';
      case Priority.medium:
        return 'Medium';
      case Priority.low:
      default:
        return 'Low';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Task Manager'),
        actions: [
          IconButton(
            tooltip: 'Toggle theme',
            icon: Icon(Icons.brightness_6_rounded),
            onPressed: widget.onToggleTheme,
          ),
          IconButton(
            tooltip: 'Clear completed',
            icon: Icon(Icons.cleaning_services_outlined),
            onPressed: () {
              final completed =
                  tasksBox.values.where((t) => t.completed).toList();
              if (completed.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('No completed tasks')));
                return;
              }
              for (final t in completed) {
                tasksBox.delete(t.id);
              }
              setState(() {});
            },
          ),
        ],
      ),
      body: Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          children: [
            _buildInputRow(),
            SizedBox(height: 12),
            Expanded(child: _buildTaskList()),
          ],
        ),
      ),
    );
  }

  Widget _buildInputRow() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _taskController,
                decoration: InputDecoration(
                  hintText: 'Enter a task',
                  border: InputBorder.none,
                ),
                onSubmitted: (_) => _addTask(),
              ),
            ),
            SizedBox(width: 8),
            DropdownButton<Priority>(
              value: _selectedPriority,
              underline: SizedBox.shrink(),
              items: Priority.values.map((p) {
                return DropdownMenuItem(
                  value: p,
                  child: Row(
                    children: [
                      Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                              color: _priorityColor(p),
                              shape: BoxShape.circle)),
                      SizedBox(width: 8),
                      Text(_priorityLabel(p)),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (p) {
                if (p != null) {
                  setState(() {
                    _selectedPriority = p;
                  });
                }
              },
            ),
            SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: _addTask,
              icon: Icon(Icons.add),
              label: Text('Add'),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildTaskList() {
    return ValueListenableBuilder(
      valueListenable: tasksBox.listenable(),
      builder: (context, Box<Task> box, _) {
        final items = _tasks;
        if (items.isEmpty) {
          return Center(
            child: Text('No tasks yet — add one above!',
                style: TextStyle(fontSize: 16)),
          );
        }
        return ListView.separated(
          itemCount: items.length,
          separatorBuilder: (_, __) => SizedBox(height: 6),
          itemBuilder: (context, index) {
            final task = items[index];
            return Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              child: ListTile(
                leading: Checkbox(
                  value: task.completed,
                  onChanged: (_) => _toggleComplete(task),
                ),
                title: GestureDetector(
                  onTap: () => _editTaskName(task),
                  child: Text(
                    task.name,
                    style: TextStyle(
                      decoration: task.completed
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                subtitle: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _priorityColor(task.priority).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                  color: _priorityColor(task.priority),
                                  shape: BoxShape.circle)),
                          SizedBox(width: 8),
                          Text(_priorityLabel(task.priority)),
                        ],
                      ),
                    ),
                    SizedBox(width: 12),
                    Text(task.completed ? 'Completed' : 'Pending'),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Priority change
                    PopupMenuButton<Priority>(
                      tooltip: 'Change priority',
                      onSelected: (p) => _changePriority(task, p),
                      itemBuilder: (ctx) => Priority.values.map((p) {
                        return PopupMenuItem(
                          value: p,
                          child: Row(
                            children: [
                              Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                      color: _priorityColor(p),
                                      shape: BoxShape.circle)),
                              SizedBox(width: 8),
                              Text(_priorityLabel(p)),
                            ],
                          ),
                        );
                      }).toList(),
                      child: Icon(Icons.flag_outlined),
                    ),
                    IconButton(
                      tooltip: 'Delete task',
                      icon: Icon(Icons.delete_outline),
                      onPressed: () => _confirmDelete(task),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _confirmDelete(Task task) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete task?'),
        content: Text('Are you sure you want to delete "${task.name}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              _deleteTask(task);
              Navigator.pop(ctx);
            },
            child: Text('Delete'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
          ),
        ],
      ),
    );
  }
}

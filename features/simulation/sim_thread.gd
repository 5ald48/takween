class_name SimThread
extends RefCounted
## A dedicated worker thread that runs one job (the simulation tick) on request.
## The owner calls kick() to start a tick and wait_idle() before touching shared data.
## The job itself may use WorkerThreadPool for extra parallelism.

var _thread: Thread = Thread.new()
var _go: Semaphore = Semaphore.new()
var _done: Semaphore = Semaphore.new()
var _work: Callable
var _running: bool = false
var _busy: bool = false
var _quit: bool = false


func start(work: Callable) -> void:
	if _running:
		return
	_work = work
	_quit = false
	_running = true
	_thread.start(_loop)


## Starts one run of the job. Does nothing if the previous run has not been waited for.
func kick() -> void:
	if _running and not _busy:
		_busy = true
		_go.post()


## Blocks until the current run (if any) has finished.
func wait_idle() -> void:
	if _busy:
		_done.wait()
		_busy = false


func stop() -> void:
	if not _running:
		return
	wait_idle()
	_quit = true
	_go.post()
	_thread.wait_to_finish()
	_running = false


func is_running() -> bool:
	return _running


func _loop() -> void:
	while true:
		_go.wait()
		if _quit:
			return
		_work.call()
		_done.post()

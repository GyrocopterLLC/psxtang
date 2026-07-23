import time

from rich.progress import BarColumn, Progress, TaskProgressColumn, TextColumn

progress = Progress(
    TextColumn("[progress.description]{task.description}"),
    BarColumn(),
    TaskProgressColumn(),
)
progress.start()
try:
    task1 = progress.add_task("[red]Downloading...", total=100)
    task2 = progress.add_task("[green]Processing...", total=100)
    task3 = progress.add_task("[cyan]Cooking...", total=100)

    progress.tasks

    while not progress.finished:
        progress.update(task1, advance=0.5)
        progress.update(task2, advance=0.3)
        progress.update(task3, advance=0.9)
        time.sleep(0.02)

    progress.reset(task1)
    progress.reset(task2)
    progress.reset(task3)

    for t in progress.tasks:
        if t.id == task1:
            t.description = "[red]Coloring..."
    # task1 = progress.add_task("[red]Coloring...", total=100)
    # task2 = progress.add_task("[green]Smoking...", total=100)
    # task3 = progress.add_task("[cyan]Reticulating splines...", total=100)
    while not progress.finished:
        progress.update(task1, advance=0.5)
        progress.update(task2, advance=0.3)
        progress.update(task3, advance=0.9)
        time.sleep(0.02)
finally:
    progress.stop()

import tkinter as tk
from tkinter import messagebox, ttk
from database import validate_login, get_athlete_summary


# ----The Login Function--------- #

def login():

    username = entry_username.get().strip()
    password = entry_password.get().strip()

    result = validate_login(username, password)

    if result:
        messagebox.showinfo("Success", "Login successful!")
        root.withdraw()
        open_summary_window()

    else:
        messagebox.showerror("Error", "Invalid username or password")


# --- SUMMARY WINDOW ------- #

def open_summary_window():

    summary_window = tk.Toplevel(root)
    summary_window.title("Athlete Trials Summary")
    summary_window.geometry("1400x600")

    #---for search bar----#

    search_frame = tk.Frame(summary_window)
    search_frame.pack(fill="x", padx=10, pady=10)

    search_var = tk.StringVar()

    search_entry = tk.Entry(
        search_frame,
        textvariable=search_var,
        width=40,
        font=("Arial", 12)
    )

    search_entry.pack(side="left", padx=5)


    # ---------- TABLE ---------- #

    columns = (
        "Athlete",
        "Trials Scheduled",
        "Trials Completed",
        "Wins",
        "Eligible Equipment",
        "Total Sponsorship",
        "Last Trial Date"
    )

    tree = ttk.Treeview(
        summary_window,
        columns=columns,
        show="headings",
        height=20
    )

    # Column headings
    for col in columns:
        tree.heading(col, text=col)
        tree.column(col, width=180, anchor="center")

    tree.pack(fill="both", expand=True, padx=10, pady=10)

    # ---------- SCROLLBAR ---------- #

    scrollbar = ttk.Scrollbar(
        summary_window,
        orient="vertical",
        command=tree.yview
    )

    tree.configure(yscrollcommand=scrollbar.set)

    scrollbar.pack(side="right", fill="y")

    # ---------- LOAD DATA FUNCTION ---------- #

    def load_data(search_text=""):

        # Clear table
        for item in tree.get_children():
            tree.delete(item)

        data = get_athlete_summary()

        for row in data:

            athlete_name = (
                f"{row[1]} {row[2]}, "
                f"{row[3]}, "
                f"{row[4]}"
            )

            # Format date
            last_date = row[-1]

            if last_date is None:
                last_date = "N/A"
            else:
                last_date = last_date.strftime("%d-%m-%Y")

            values = (
                athlete_name,
                row[5],
                row[6],
                row[7],
                row[8],
                row[9],
                last_date
            )

            # SEARCH FILTER
            if search_text.lower() in athlete_name.lower():
                tree.insert("", "end", values=values)

    # ---------- SEARCH FUNCTION ---------- #

    def search():
        search_text = search_var.get()
        load_data(search_text)

    # ---------- SEARCH BUTTON ---------- #

    search_button = tk.Button(
        search_frame,
        text="Find",
        command=search,
        bg="#63b8c6",
        fg="black",
        font=("Arial", 11, "bold"),
        padx=15
    )

    search_button.pack(side="left", padx=5)

    # Load all data initially
    load_data()


# ---------------- MAIN LOGIN WINDOW ---------------- #

root = tk.Tk()
root.title("IOMC Trials Management")
root.geometry("500x400")

# Header
header = tk.Label(
    root,
    text="IOMC Trials Management 🥇",
    bg="#63b8c6",
    fg="black",
    font=("Arial", 20, "bold"),
    pady=15
)

header.pack(fill="x")

# Title
title = tk.Label(
    root,
    text="Log in",
    font=("Arial", 22)
)

title.pack(pady=30)

# Username
entry_username = tk.Entry(
    root,
    width=30,
    font=("Arial", 12)
)

entry_username.pack(pady=10)
entry_username.insert(0, "")

# Password
entry_password = tk.Entry(
    root,
    width=30,
    show="*",
    font=("Arial", 12)
)

entry_password.pack(pady=10)
entry_password.insert(0, "")

# Login Button
btn = tk.Button(
    root,
    text="Log in",
    command=login,
    bg="#63b8c6",
    font=("Arial", 12, "bold"),
    padx=20,
    pady=5
)

btn.pack(pady=25)

root.mainloop()
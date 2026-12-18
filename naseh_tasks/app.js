document.addEventListener('DOMContentLoaded', () => {
    // Selectors
    const taskInput = document.getElementById('taskInput');
    const addTaskBtn = document.getElementById('addTaskBtn');
    const taskList = document.getElementById('taskList');
    const taskCountText = document.getElementById('task-count');
    const currentListTitle = document.getElementById('current-list-title');
    const emptyState = document.getElementById('empty-state');
    const menuToggle = document.getElementById('menuToggle');
    const sidebar = document.getElementById('sidebar');
    const overlay = document.getElementById('overlay');
    const navItems = document.querySelectorAll('.nav-item');

    // State
    let tasks = JSON.parse(localStorage.getItem('naseh_tasks')) || [];
    let currentFilter = 'all';

    // Functions
    const saveTasks = () => {
        localStorage.setItem('naseh_tasks', JSON.stringify(tasks));
    };

    const updateTaskCount = () => {
        const activeTasks = tasks.filter(t => !t.completed).length;
        taskCountText.textContent = activeTasks === 1 
            ? 'لديك مهمة واحدة متبقية' 
            : activeTasks === 2 
                ? 'لديك مهمتان متبقيتان'
                : `لديك ${activeTasks} مهام متبقية`;
    };

    const renderTasks = () => {
        taskList.innerHTML = '';
        
        const filteredTasks = tasks.filter(task => {
            if (currentFilter === 'all') return true;
            if (currentFilter === 'completed') return task.completed;
            return task.category === currentFilter;
        });

        if (filteredTasks.length === 0) {
            emptyState.style.display = 'flex';
        } else {
            emptyState.style.display = 'none';
            filteredTasks.forEach(task => {
                const card = document.createElement('div');
                card.className = `task-card ${task.completed ? 'completed' : ''}`;
                card.innerHTML = `
                    <div class="checkbox" onclick="toggleTask('${task.id}')">
                        <i class="fas fa-check"></i>
                    </div>
                    <div class="task-content" onclick="toggleTask('${task.id}')">
                        <span class="task-text">${task.text}</span>
                    </div>
                    <button class="btn-delete" onclick="deleteTask('${task.id}')">
                        <i class="fas fa-trash-alt"></i>
                    </button>
                `;
                taskList.appendChild(card);
            });
        }
        updateTaskCount();
    };

    const addTask = () => {
        const text = taskInput.value.trim();
        if (text === '') return;

        const newTask = {
            id: Date.now().toString(),
            text: text,
            completed: false,
            category: (currentFilter === 'all' || currentFilter === 'completed') ? 'all' : currentFilter,
            createdAt: new Date()
        };

        tasks.unshift(newTask);
        saveTasks();
        taskInput.value = '';
        renderTasks();
    };

    window.toggleTask = (id) => {
        tasks = tasks.map(t => t.id === id ? { ...t, completed: !t.completed } : t);
        saveTasks();
        renderTasks();
    };

    window.deleteTask = (id) => {
        tasks = tasks.filter(t => t.id !== id);
        saveTasks();
        renderTasks();
    };

    // Event Listeners
    addTaskBtn.addEventListener('click', addTask);
    taskInput.addEventListener('keypress', (e) => {
        if (e.key === 'Enter') addTask();
    });

    navItems.forEach(item => {
        item.addEventListener('click', () => {
            if (!item.dataset.filter) return;
            
            navItems.forEach(i => i.classList.remove('active'));
            item.classList.add('active');
            
            currentFilter = item.dataset.filter;
            currentListTitle.textContent = item.querySelector('span').textContent;
            
            // Close mobile sidebar
            sidebar.classList.remove('open');
            overlay.classList.remove('show');
            
            renderTasks();
        });
    });

    menuToggle.addEventListener('click', () => {
        sidebar.classList.add('open');
        overlay.classList.add('show');
    });

    overlay.addEventListener('click', () => {
        sidebar.classList.remove('open');
        overlay.classList.remove('show');
    });

    // Initial Render
    renderTasks();
});

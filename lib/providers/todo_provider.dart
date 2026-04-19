// lib/providers/todo_provider.dart

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../data/models/todo_model.dart';
import '../data/services/todo_repository.dart';

// Tambahkan status loadingMore untuk paginasi
enum TodoStatus { initial, loading, loadingMore, success, error }

class TodoProvider extends ChangeNotifier {
  TodoProvider({TodoRepository? repository})
      : _repository = repository ?? TodoRepository();

  final TodoRepository _repository;

  // ── State ────────────────────────────────────
  TodoStatus _status = TodoStatus.initial;
  List<TodoModel> _todos = [];
  TodoModel? _selectedTodo;
  String _errorMessage = '';
  String _searchQuery = '';

  // State Paginasi
  int _currentPage = 1;
  final int _perPage = 10;
  bool _hasMore = true;

  // State Filter ('all', 'completed', 'uncompleted')
  String _filter = 'all';

  // ── Getters ──────────────────────────────────
  TodoStatus get status       => _status;
  TodoModel? get selectedTodo => _selectedTodo;
  String get errorMessage     => _errorMessage;
  bool get hasMore            => _hasMore;
  String get filter           => _filter;

  // Getters List Berdasarkan Pencarian & Filter
  List<TodoModel> get todos {
    Iterable<TodoModel> filtered = _todos;

    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((t) => t.title.toLowerCase().contains(_searchQuery.toLowerCase()));
    }

    if (_filter == 'completed') {
      filtered = filtered.where((t) => t.isDone);
    } else if (_filter == 'uncompleted') {
      filtered = filtered.where((t) => !t.isDone);
    }

    return filtered.toList();
  }

  // Statistik untuk HomeScreen
  int get totalTodos   => _todos.length;
  int get doneTodos    => _todos.where((t) => t.isDone).length;
  int get pendingTodos => totalTodos - doneTodos;
  double get completionPercentage => totalTodos == 0 ? 0.0 : doneTodos / totalTodos;

  // ── Setter Filter ────────────────────────────
  void setFilter(String newFilter) {
    _filter = newFilter;
    notifyListeners();
  }

  // ── Load Todos (Dengan Paginasi) ──────────────
  Future<void> loadTodos({required String authToken, bool refresh = false}) async {
    if (refresh) {
      _currentPage = 1;
      _hasMore = true;
      _todos.clear();
      _setStatus(TodoStatus.loading);
    } else {
      if (!_hasMore || _status == TodoStatus.loadingMore) return;
      _setStatus(TodoStatus.loadingMore);
    }

    final result = await _repository.getTodos(
      authToken: authToken,
      page: _currentPage,
      perPage: _perPage,
    );

    if (result.success && result.data != null) {
      if (result.data!.length < _perPage) {
        _hasMore = false; // Jika sisa data yang didapat kurang dari 10, hentikan scroll paginasi
      }
      _todos.addAll(result.data!);
      _currentPage++;
      _setStatus(TodoStatus.success);
    } else {
      _errorMessage = result.message;
      _setStatus(TodoStatus.error);
    }
  }

  // ── Load Single Todo ──────────────────────────
  Future<void> loadTodoById({required String authToken, required String todoId}) async {
    _setStatus(TodoStatus.loading);
    final result = await _repository.getTodoById(authToken: authToken, todoId: todoId);
    if (result.success && result.data != null) {
      _selectedTodo = result.data;
      _setStatus(TodoStatus.success);
    } else {
      _errorMessage = result.message;
      _setStatus(TodoStatus.error);
    }
  }

  // ── Create Todo ───────────────────────────────
  Future<bool> addTodo({
    required String authToken,
    required String title,
    required String description,
  }) async {
    _setStatus(TodoStatus.loading);
    final result = await _repository.createTodo(authToken: authToken, title: title, description: description);
    if (result.success) {
      // Reload seluruh data (refresh) agar paginasi ke-reset dan data terbaru muncul di atas
      await loadTodos(authToken: authToken, refresh: true);
      return true;
    }
    _errorMessage = result.message;
    _setStatus(TodoStatus.error);
    return false;
  }

  // ── Update Todo ───────────────────────────────
  Future<bool> editTodo({
    required String authToken,
    required String todoId,
    required String title,
    required String description,
    required bool isDone,
  }) async {
    _setStatus(TodoStatus.loading);
    final result = await _repository.updateTodo(
      authToken: authToken, todoId: todoId, title: title, description: description, isDone: isDone,
    );
    if (result.success) {
      await Future.wait([
        loadTodoById(authToken: authToken, todoId: todoId),
        loadTodos(authToken: authToken, refresh: true), // Refresh ulang
      ]);
      return true;
    }
    _errorMessage = result.message;
    _setStatus(TodoStatus.error);
    return false;
  }

  // ── Update Cover ──────────────────────────────
  Future<bool> updateCover({
    required String authToken,
    required String todoId,
    File? imageFile,
    Uint8List? imageBytes,
    String imageFilename = 'cover.jpg',
  }) async {
    _setStatus(TodoStatus.loading);
    final result = await _repository.updateTodoCover(
      authToken: authToken, todoId: todoId, imageFile: imageFile, imageBytes: imageBytes, imageFilename: imageFilename,
    );
    if (result.success) {
      await Future.wait([
        loadTodoById(authToken: authToken, todoId: todoId),
        loadTodos(authToken: authToken, refresh: true),
      ]);
      return true;
    }
    _errorMessage = result.message;
    _setStatus(TodoStatus.error);
    return false;
  }

  // ── Delete Todo ───────────────────────────────
  Future<bool> removeTodo({required String authToken, required String todoId}) async {
    _setStatus(TodoStatus.loading);
    final result = await _repository.deleteTodo(authToken: authToken, todoId: todoId);
    if (result.success) {
      _todos.removeWhere((t) => t.id == todoId);
      _selectedTodo = null;
      _setStatus(TodoStatus.success);
      return true;
    }
    _errorMessage = result.message;
    _setStatus(TodoStatus.error);
    return false;
  }

  // ── Search ────────────────────────────────────
  void updateSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void clearSelectedTodo() {
    _selectedTodo = null;
    notifyListeners();
  }

  void _setStatus(TodoStatus status) {
    _status = status;
    notifyListeners();
  }
}
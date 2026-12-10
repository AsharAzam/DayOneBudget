import 'package:dio/dio.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/storage/token_store.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._tokens);

  final TokenStore _tokens;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _tokens.readToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }
}

class ApiClient {
  ApiClient(this._dio);

  final Dio _dio;

  factory ApiClient.create({
    required String baseUrl,
    required TokenStore tokens,
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        contentType: Headers.jsonContentType,
        headers: const {'Accept': 'application/json'},
      ),
    );
    dio.interceptors.add(AuthInterceptor(tokens));
    return ApiClient(dio);
  }

  Future<T> get<T>(String path, T Function(Object? json) decode) {
    return _send(() => _dio.get<dynamic>(path), decode);
  }

  Future<T> post<T>(
    String path,
    Object? body,
    T Function(Object? json) decode,
  ) {
    return _send(() => _dio.post<dynamic>(path, data: body), decode);
  }

  Future<T> put<T>(
    String path,
    Object? body,
    T Function(Object? json) decode,
  ) {
    return _send(() => _dio.put<dynamic>(path, data: body), decode);
  }

  Future<void> postVoid(String path, Object? body) async {
    try {
      await _dio.post<dynamic>(path, data: body);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> delete(String path) async {
    try {
      await _dio.delete<dynamic>(path);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<T> _send<T>(
    Future<Response<dynamic>> Function() send,
    T Function(Object? json) decode,
  ) async {
    try {
      final response = await send();
      return decode(response.data);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }
}

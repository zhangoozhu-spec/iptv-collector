import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { ProxySettings } from '../model/Models';

export class HttpService {
  private static buildHeaders(proxy: ProxySettings): Record<string, string> {
    const headers: Record<string, string> = {
      'User-Agent': 'Mozilla/5.0 (HarmonyOS; YunQiIPTV/1.0)',
      'Accept': '*/*'
    };
    if (proxy.enabled && proxy.username.length > 0) {
      const raw: string = `${proxy.username}:${proxy.password}`;
      const bytes: Uint8Array = new util.TextEncoder().encodeInto(raw);
      const token: string = new util.Base64Helper().encodeToStringSync(bytes);
      headers['Proxy-Authorization'] = `Basic ${token}`;
    }
    return headers;
  }

  private static buildOptions(proxy: ProxySettings, method: http.RequestMethod,
    timeout: number): http.HttpRequestOptions {
    const options: http.HttpRequestOptions = {
      method: method,
      expectDataType: http.HttpDataType.STRING,
      usingCache: false,
      connectTimeout: timeout,
      readTimeout: timeout,
      maxLimit: 20 * 1024 * 1024,
      header: HttpService.buildHeaders(proxy)
    };
    if (proxy.enabled) {
      if (proxy.host.length === 0 || proxy.port <= 0) {
        throw new Error('代理已开启，但 host 或端口无效');
      }
      const proxyConfig: http.HttpProxy = {
        host: proxy.host,
        port: proxy.port,
        exclusionList: ['127.0.0.1', 'localhost']
      };
      options.usingProxy = proxyConfig;
    } else {
      options.usingProxy = false;
    }
    return options;
  }

  static async fetchText(url: string, proxy: ProxySettings): Promise<string> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = HttpService.buildOptions(proxy, http.RequestMethod.GET, 25000);
      const response: http.HttpResponse = await request.request(url, options);
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error(`HTTP ${response.responseCode}`);
      }
      if (typeof response.result === 'string') {
        return response.result;
      }
      return JSON.stringify(response.result);
    } catch (err) {
      throw new Error(HttpService.errorText(err as Object));
    } finally {
      request.destroy();
    }
  }

  static async probe(url: string, proxy: ProxySettings): Promise<number> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = HttpService.buildOptions(proxy, http.RequestMethod.HEAD, 12000);
      const response: http.HttpResponse = await request.request(url, options);
      return response.responseCode;
    } catch (err) {
      throw new Error(HttpService.errorText(err as Object));
    } finally {
      request.destroy();
    }
  }

  static errorText(err: Object): string {
    const be: BusinessError = err as BusinessError;
    if (typeof be.code === 'number') {
      return HttpService.describeCode(be.code);
    }
    const error: Error = err as Error;
    if (error.message !== undefined && error.message.length > 0) {
      return error.message;
    }
    return '网络请求失败';
  }

  private static describeCode(code: number): string {
    switch (code) {
      case 201:
        return '缺少网络权限';
      case 2300005:
        return '代理服务器域名解析失败';
      case 2300006:
        return '目标域名解析失败';
      case 2300007:
        return '连接服务器失败，请检查代理 host/端口';
      case 2300008:
        return '服务器响应异常';
      case 2300009:
        return '资源访问被拒绝';
      case 2300018:
        return '数据传输不完整';
      case 2300028:
        return '请求超时';
      case 2300047:
        return '重定向次数过多';
      case 2300052:
        return '服务器无响应';
      case 2300077:
        return 'CA 证书不可用';
      case 2300094:
        return '代理/服务器认证失败';
      case 2300997:
        return '系统禁止明文 HTTP 请求';
      case 2300998:
        return '该域名被禁止访问';
      default:
        return `网络请求失败（${code}）`;
    }
  }
}
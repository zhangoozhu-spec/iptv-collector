import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { ProxySettings } from '../model/Models';

export class ProxyManager {
  static async apply(proxy: ProxySettings): Promise<void> {
    if (!proxy.enabled || proxy.host.length === 0 || proxy.port <= 0) {
      await ProxyManager.clear();
      return;
    }
    await new Promise<void>((resolve: () => void, reject: (reason: Error) => void) => {
      const config: webview.ProxyConfig = new webview.ProxyConfig();
      config.insertProxyRule('http', proxy.host, proxy.port, proxy.username, proxy.password);
      config.insertProxyRule('https', proxy.host, proxy.port, proxy.username, proxy.password);
      config.insertBypassRule('127.0.0.1');
      config.insertBypassRule('localhost');
      webview.ProxyController.applyProxyOverride(config, (err: BusinessError) => {
        if (err && err.code !== 0) {
          reject(new Error(`应用网页代理失败：${err.message}`));
          return;
        }
        resolve();
      });
    });
  }

  static async clear(): Promise<void> {
    await new Promise<void>((resolve: () => void) => {
      webview.ProxyController.removeProxyOverride((err: BusinessError) => {
        resolve();
      });
    });
  }
}
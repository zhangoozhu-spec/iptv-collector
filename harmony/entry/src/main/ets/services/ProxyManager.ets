import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { ProxySettings } from '../model/Models';

export class ProxyManager {
  static async apply(proxy: ProxySettings): Promise<void> {
    if (!proxy.enabled || proxy.host.length === 0 || proxy.port <= 0) {
      await ProxyManager.clear();
      return;
    }
    const auth: string = proxy.username.length > 0
      ? `${encodeURIComponent(proxy.username)}:${encodeURIComponent(proxy.password)}@`
      : '';
    const proxyUrl: string = `http://${auth}${proxy.host}:${proxy.port}`;
    await new Promise<void>((resolve: () => void) => {
      try {
        const config: webview.ProxyConfig = new webview.ProxyConfig();
        config.insertProxyRule(proxyUrl, webview.ProxySchemeFilter.MATCH_ALL_SCHEMES);
        config.insertBypassRule('127.0.0.1');
        config.insertBypassRule('localhost');
        webview.ProxyController.applyProxyOverride(config, () => {
          resolve();
        });
      } catch (error) {
        console.error(`apply web proxy failed: ${(error as BusinessError).message}`);
        resolve();
      }
    });
  }

  static async clear(): Promise<void> {
    await new Promise<void>((resolve: () => void) => {
      try {
        webview.ProxyController.removeProxyOverride(() => {
          resolve();
        });
      } catch (error) {
        console.error(`remove web proxy failed: ${(error as BusinessError).message}`);
        resolve();
      }
    });
  }
}
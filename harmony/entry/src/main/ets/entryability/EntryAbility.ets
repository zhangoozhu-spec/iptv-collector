import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'onCreate');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, `loadContent failed: ${err.code}`);
        return;
      }
      hilog.info(DOMAIN, TAG, 'loadContent succeeded');
    });

    try {
      const mainWindow: window.Window = windowStage.getMainWindowSync();
      Promise.resolve(mainWindow.setWindowBackgroundColor('#080D1A')).catch((err: BusinessError) => {
        hilog.error(DOMAIN, TAG, `setWindowBackgroundColor failed: ${err.code}`);
      });
      Promise.resolve(mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#0B1024',
        statusBarContentColor: '#FFFFFF',
        navigationBarColor: '#0B1024',
        navigationBarContentColor: '#FFFFFF'
      })).catch((err: BusinessError) => {
        hilog.error(DOMAIN, TAG, `setWindowSystemBarProperties failed: ${err.code}`);
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, `getMainWindowSync failed: ${(err as BusinessError).code}`);
    }
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'onBackground');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'onDestroy');
  }
}
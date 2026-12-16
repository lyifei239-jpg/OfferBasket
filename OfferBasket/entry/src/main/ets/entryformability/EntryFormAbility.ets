/**
 * 服务卡片入口（FormExtensionAbility）：向桌面提供「本周日程 / 下一场」卡片数据。
 * - onAddForm：返回初始卡片数据，并登记 formId（供应用内变更后 updateForm）
 * - onUpdateForm：系统定时刷新时重新读取本地数据推送
 * - onRemoveForm：卡片被移除时注销 formId
 */
import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { appStore } from '../store/ApplicationStore';
import { buildCardData, pushCardUpdate, saveFormId } from '../service/CardService';

const DOMAIN: number = 0x0000;
const TAG: string = 'EntryFormAbility';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    let formId = '';
    if (want && want.parameters) {
      const v = want.parameters['ohos.extra.param.key.form_identity'];
      if (typeof v === 'string') {
        formId = v;
      }
    }
    const data = buildCardData(appStore.cardSnapshot());
    // 卡片上下文里同样初始化本地数据，随后登记 formId 并把最新数据推给它
    const ctx = this.context;
    appStore.init(ctx).then(() => {
      return saveFormId(ctx, formId, true);
    }).then(() => {
      return pushCardUpdate(ctx, buildCardData(appStore.cardSnapshot()));
    }).catch((err: Object) => {
      hilog.warn(DOMAIN, TAG, 'onAddForm follow-up failed: %{public}s', JSON.stringify(err));
    });
    return formBindingData.createFormBindingData(data);
  }

  onUpdateForm(formId: string): void {
    const ctx = this.context;
    appStore.init(ctx).then(() => {
      return pushCardUpdate(ctx, buildCardData(appStore.cardSnapshot()));
    }).catch((err: Object) => {
      hilog.warn(DOMAIN, TAG, 'onUpdateForm failed: %{public}s', JSON.stringify(err));
    });
  }

  onRemoveForm(formId: string): void {
    const ctx = this.context;
    saveFormId(ctx, formId, false).catch((err: Object) => {
      hilog.warn(DOMAIN, TAG, 'onRemoveForm failed: %{public}s', JSON.stringify(err));
    });
  }

  onAcquireFormState(want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}

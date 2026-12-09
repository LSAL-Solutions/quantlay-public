import {applyTypography} from './typography_bridge.js';
import React from 'react';
import {createRoot} from 'react-dom/client';
import {OptionList} from './conversation-ui/components/tool-ui/option-list';
import {safeParseSerializableOptionList} from './conversation-ui/components/tool-ui/option-list/schema';
import {DataTable} from './conversation-ui/components/tool-ui/data-table';
import {safeParseSerializableDataTable} from './conversation-ui/components/tool-ui/data-table/schema';
import {ApprovalCard} from './conversation-ui/components/tool-ui/approval-card';
import {safeParseSerializableApprovalCard} from './conversation-ui/components/tool-ui/approval-card/schema';
import css from './conversation.generated.css';

type State = {kind:string; payload:unknown; colors:Record<string,string>; scale:number; typography:Record<string,string>; enabled:boolean};
function mount(host:HTMLElement, serialized:string, onAction:(s:string)=>void, onHeight:(h:number)=>void, onError:(s:string)=>void) {
  const shadow = host.attachShadow({mode:'open'});
  const style = document.createElement('style'); style.textContent = css; shadow.append(style);
  const container = document.createElement('div'); shadow.append(container);
  const root = createRoot(container); let disposed=false;
  const observer = new ResizeObserver(() => { if (!disposed) onHeight(Math.ceil(container.getBoundingClientRect().height)); }); observer.observe(container);
  function update(encoded:string) {
    try {
      const state:State = JSON.parse(encoded);
      for (const [key,value] of Object.entries(state.colors)) host.style.setProperty(`--ql-${key}`,value);
      applyTypography(host, state.typography);
      container.style.pointerEvents=state.enabled?'auto':'none';
      container.inert = !state.enabled;
      // Card controls own their receipt state; IDs bind actions to the rendered tool.
      const action = (id:string,value:unknown) => { if (state.enabled && !disposed) onAction(JSON.stringify({id,value})); };
      let card:React.ReactNode;
      if (state.kind==='options') {
        const p=safeParseSerializableOptionList(state.payload); if(!p) throw Error('Invalid option list');
        card=<OptionList {...p} className="ql-direct-options" onChange={value=>action(p.id,value)} />;
      } else if(state.kind==='table') {
        const p=safeParseSerializableDataTable(state.payload); if(!p) throw Error('Invalid data table');
        card=<DataTable {...p} />;
      } else if(state.kind==='review') {
        const p=safeParseSerializableApprovalCard(state.payload); if(!p) throw Error('Invalid review');
        card=<ApprovalCard {...p} onConfirm={()=>action(p.id,'approved')} onCancel={()=>action(p.id,'denied')} />;
      } else throw Error('Unknown tool UI');
      root.render(card);
    } catch (e) { onError(String(e)); }
  }
  update(serialized);
  return {update,dispose(){disposed=true;observer.disconnect();root.unmount();host.replaceChildren();}};
}
Object.assign(globalThis,{quantlayConversation:{mount}});

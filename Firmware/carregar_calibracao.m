function carregar_calibracao(mdl)
% Reaplica as variaveis de ecu_calibracao.m no Model Workspace.
% Salve o modelo depois. Por padrao a saida do injetor fica inibida.
if nargin==0, mdl=bdroot; end
c=ecu_calibracao();
w=get_param(mdl,'ModelWorkspace');
n=fieldnames(c);
for i=1:numel(n), assignin(w,n{i},c.(n{i})); end
end

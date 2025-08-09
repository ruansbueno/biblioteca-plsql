create schema PKG_BIBLIOTECA;
set search_path to PKG_BIBLIOTECA;

/*CÓDIGO GERADO PELO SQL POWER ARCHTECT*/


CREATE TABLE PKG_BIBLIOTECA.Tb_Parametro (
                nu_dias_locacao INTEGER NOT NULL,
                nu_multiplicador_adicional NUMERIC(10,2) NOT NULL,
                vl_multa_diaria NUMERIC(10,2) NOT NULL,
                nu_prazo_pagamento INTEGER NOT NULL
);

CREATE TABLE PKG_BIBLIOTECA.Tb_Usuario (
                id_usuario INTEGER NOT NULL,
                cpf_usuario VARCHAR(11) NOT NULL,
                nm_usuario VARCHAR(60) NOT NULL,
                fl_ativo BOOLEAN,
                CONSTRAINT tb_usuario_pk PRIMARY KEY (id_usuario)
);


CREATE UNIQUE INDEX tb_usuario_idx
 ON PKG_BIBLIOTECA.Tb_Usuario
 ( cpf_usuario );

CREATE TABLE PKG_BIBLIOTECA.Tb_Livro (
                id_livro INTEGER NOT NULL,
                nm_livro VARCHAR(60) NOT NULL,
                nm_autor VARCHAR(60) NOT NULL,
                CONSTRAINT tb_livro_pk PRIMARY KEY (id_livro)
);


CREATE TABLE PKG_BIBLIOTECA.Tb_Exemplar (
                id_exemplar INTEGER NOT NULL,
                id_livro INTEGER NOT NULL,
                dt_compra DATE NOT NULL,
                fl_ativo BOOLEAN NOT NULL DEFAULT TRUE,
                CONSTRAINT tb_exemplar_pk PRIMARY KEY (id_exemplar)
);



CREATE TABLE PKG_BIBLIOTECA.Tb_Emprestimo (
                id_emprestimo INTEGER NOT NULL,
                id_exemplar INTEGER NOT NULL,
                id_usuario INTEGER NOT NULL,
                dt_emprestimo DATE NOT NULL,
                dt_devolucao DATE,
                vl_multa NUMERIC(10,2),
                dt_pagamento DATE,
                CONSTRAINT tb_emprestimo_pk PRIMARY KEY (id_emprestimo)
);


ALTER TABLE PKG_BIBLIOTECA.Tb_Emprestimo ADD CONSTRAINT tb_usuario_tb_emprestimo_fk
FOREIGN KEY (id_usuario)
REFERENCES PKG_BIBLIOTECA.Tb_Usuario (id_usuario)
ON DELETE NO ACTION
ON UPDATE NO ACTION
NOT DEFERRABLE;

ALTER TABLE PKG_BIBLIOTECA.Tb_Exemplar ADD CONSTRAINT tb_livro_tb_exemplar_fk
FOREIGN KEY (id_livro)
REFERENCES PKG_BIBLIOTECA.Tb_Livro (id_livro)
ON DELETE NO ACTION
ON UPDATE NO ACTION
NOT DEFERRABLE;

ALTER TABLE PKG_BIBLIOTECA.Tb_Emprestimo ADD CONSTRAINT tb_exemplar_tb_emprestimo_fk
FOREIGN KEY (id_exemplar)
REFERENCES PKG_BIBLIOTECA.Tb_Exemplar (id_exemplar)
ON DELETE NO ACTION
ON UPDATE NO ACTION
NOT DEFERRABLE;

/* PROCEDURES REQUERIDAS - 'INTERFACE DO USUÁRIO' */

create or replace procedure PROC_ATUALIZAR_STATUS_USUARIO(p_usuario integer)
language plpgsql
as
$$
declare 
	ctrl_status_usuario integer;
	prazo_pagamento 	integer;
	status_usuario 		boolean;
begin

	select nu_prazo_pagamento into prazo_pagamento from tb_parametro;
	
	select 1 into ctrl_status_usuario from tb_emprestimo
	where id_usuario = p_usuario
	and dt_pagamento is null
	and dt_devolucao is not null
	and dt_devolucao - current_date > prazo_pagamento
	limit 1;
	
	if ctrl_status_usuario = 1 then
		update tb_usuario
		set fl_ativo = false
		where id_usuario = p_usuario;
		
		raise notice 'Usuário bloqueado';
	else
		select fl_ativo into status_usuario from tb_usuario
		where id_usuario = p_usuario;
		
		if status_usuario is false then
			update tb_usuario
			set fl_ativo = true 
			where id_usuario = p_usuario;
			
			raise notice 'Usuário Reativado';
		end if;
	end if;
end;
$$

create or replace procedure PROC_REALIZAR_EMPRESTIMO(p_id_exemplar integer, p_id_usuario integer)
language plpgsql
as
$$
begin
	insert into tb_emprestimo values (null, p_id_exemplar, p_id_usuario);
end;
$$

create or replace procedure PROC_REGISTRAR_DEVOLUCAO(p_id_emprestimo integer)
language plpgsql
as
$$
begin
	update tb_emprestimo
	set dt_devolucao = current_date
	where id_emprestimo = p_id_emprestimo;
end;
$$

create or replace procedure PROC_PAGAR_MULTA(p_id_emprestimo integer)
language plpgsql
as
$$
declare 
	valor_pago decimal;
begin
	update tb_emprestimo
	set dt_pagamento = current_date
	where id_emprestimo = p_id_emprestimo;
	
	select vl_multa into valor_pago 
	from tb_emprestimo 
	where id_emprestimo = p_id_emprestimo;
	
	raise notice 'Valor pago: %', valor_pago;
end;
$$

create or replace procedure PROC_ALTERAR_STATUS_EXEMPLAR(p_id_exemplar integer, p_status boolean)
language plpgsql
as
$$
begin
	update tb_exemplar
	set fl_ativo = p_status
	where id_exemplar = p_id_exemplar;
end;
$$


/* Segurança Tb_Parametro */

create or replace function fn_seguranca_parametro()
returns trigger
language plpgsql
as

$$
declare 
	ctrl integer;
begin
	if TG_OP = 'DELETE' then
		raise exception 'Não é possível deletar parâmetros do sistema.';
	elsif TG_OP = 'INSERT' then 
		select 1 into ctrl from tb_parametro;
		
		if ctrl = 1 then
			raise exception 'Não é possível adicionar dados nessa tabela.';
		end if;
	else
		if NEW.vl_multa_diaria < OLD.vl_multa_diaria then
			raise exception 'O novo valor da multa não pode ser inferior ao valor anterior.';
		end if;
	end if;
	
	return NEW;
end;
$$

create trigger tg_binsdelup_tb_parametro
before insert or delete or update on Tb_Parametro
for each row
execute function fn_seguranca_parametro();

/* Inserção dos parâmetros do sistema */
insert into tb_parametro values (7,1.00,7,1.50);

/* Aplicação de Regras Tb_usuário */

create sequence sq_usuario;

create or replace function fn_normaliza_usuario()
returns trigger
language plpgsql
as

$$
begin
	NEW.nm_usuario := atividade02.fn_normaliza(NEW.nm_usuario);
	
	if TG_OP = 'INSERT' then
		NEW.id_usuario := nextval('sq_usuario');
	end if;
	
	return NEW;
end;
$$

create trigger tg_binsup_tb_usuario
before insert or update on tb_usuario
for each row
execute function fn_normaliza_usuario();

create or replace function fn_seguranca_usuario()
returns trigger
language plpgsql
as

$$
declare 
	ctrl_usuario integer;
begin
	select 1 into ctrl_usuario from tb_emprestimo where id_usuario = OLD.id_usuario;
	
	if ctrl_usuario = 1 then
		raise exception 'Um usuário com registros de empréstimos não pode ser deletado';
	end if;
	
	return OLD;
end;
$$

create trigger tg_bdel_tb_usuario
before delete on tb_usuario
for each row
execute function fn_seguranca_usuario();

/*Aplicação da normalização dos dados da tabela tb_livro */

create sequence sq_livro;

create or replace function fn_normaliza_livro()
returns trigger 
language plpgsql
as
$$
begin
	if TG_OP = 'INSERT' then
		NEW.id_livro := nextval('sq_livro');
	end if;

	NEW.nm_livro := atividade02.fn_normaliza(NEW.nm_livro);
	NEW.nm_autor := atividade02.fn_normaliza(NEW.nm_autor);
	return NEW;
end;
$$

create trigger tg_binsup_tb_livro
before insert or update on Tb_Livro
for each row
execute function fn_normaliza_livro();

/* Segurança da tabela Tb_livro */

create or replace function fn_seguranca_livro()
returns trigger
language plpgsql
as
$$
declare 
	ctrl_livro integer;
begin
	select 1 into ctrl_livro 
	from tb_emprestimo A, tb_exemplar B 
	where A.id_exemplar = B.id_exemplar and
	B.id_livro = OLD.id_livro;
	
	if ctrl_livro = 1 then
		raise exception 'Um livro já emprestado não pode ser deletado nem alterado.';
	end if;
end;
$$

create trigger tg_bdelup_tb_livro
before delete or update on tb_livro
for each row
execute function fn_seguranca_livro();

/* Aplicação da normalização na Tb_Exemplar */

create sequence sq_exemplar;

create or replace function fn_normaliza_exemplar()
returns trigger
language plpgsql
as
$$
begin
	NEW.id_exemplar = nextval('sq_exemplar');
	return NEW;
end
$$

create trigger tg_bins_tb_exemplar
before insert on tb_exemplar
for each row
execute function fn_normaliza_exemplar();

/* Aplicação da segurança na tabela tb_exemplar*/

create or replace function fn_seguranca_exemplar()
returns trigger
language plpgsql
as
$$
declare 
	ctrl_exemplar integer;
begin
	if TG_OP = 'UPDATE' then
		if NEW.id_exemplar != OLD.id_exemplar then
			raise exception 'O id do exemplar não pode ser alterado.';
		elsif NEW.id_livro != OLD.id_livro then
			raise exception 'O id do livro não pode ser alterado.';
		elsif NEW.dt_compra != OLD.dt_compra then
			raise exception 'O id do livro não pode ser alterado.';
		else 
			return NEW;
		end if;
	end if;

	select 1 into ctrl_exemplar from tb_emprestimo where id_exemplar = NEW.id_exemplar;
	if ctrl_exemplar = 1 then
		raise exception 'Um exemplar com registro de mpréstimo não pode ser  excluido.';
	end if;
	
	return OLD;
end;
$$

create trigger tg_bdelup_tb_exemplar
before delete or update on tb_exemplar
for each row
execute function fn_seguranca_exemplar();

/* Funções Úteis */

create or replace function func_verificar_disponibilidade(p_id_exemplar integer)
returns boolean
language plpgsql
as
$$
declare
	qtde_estoque_livro 	integer;
	id_livro_emprestado integer;
	qtde_emprestados    integer;
begin
	select id_livro into id_livro_emprestado
	from tb_exemplar
	where id_exemplar = p_id_exemplar;

	select count(id_exemplar) into qtde_estoque_livro
	from tb_exemplar 
	where id_livro = id_livro_emprestado
	and fl_ativo is true;

	if qtde_estoque_livro < 2 then
		return false;

	else
		select count(id_exemplar) into qtde_emprestados
		from tb_emprestimo
		where dt_devolucao is null
		and id_exemplar in ( /* Lista de exemplares do livro a ser emprestado */
			select id_exemplar from tb_exemplar 
			where id_livro = id_livro_emprestado 
			and fl_ativo is true
		);

		if qtde_emprestados = qtde_estoque_livro then
			return false;
		else
			return true;
		end if;
	end if;
end;
$$


create or replace function func_calcular_multa(p_dias_atraso integer)
returns decimal
language plpgsql
as
$$
declare
	vl_multa_p_dia decimal;
	vl_multa_final 	decimal;
begin
	select vl_multa_diaria into vl_multa_p_dia from tb_parametro;
	
	vl_multa_final := vl_multa_p_dia * p_dias_atraso;
	
	return vl_multa_final;
end;
$$

/* Aplicação de regras do negócio na Tb_Empréstimo */

create sequence sq_emprestimo;

create or replace function fn_insert_emprestimo()
returns trigger
language plpgsql
as
$$
declare 
	ctrl_usuario 	integer;
	exists_usuario 	integer;
begin 
	select 1 into ctrl_usuario
	from tb_usuario 
	where NEW.id_usuario = id_usuario 
	and fl_ativo is true;
	
	if ctrl_usuario is distinct from 1 then
		select count(id_usuario) into exists_usuario from tb_usuario where id_usuario = NEW.id_usuario;
		
		if exists_usuario < 1 then
			raise exception 'Este usuário não existe';
		else
			raise exception 'Um usuário com pendências não pode realizar novos empréstimos';
		end if;
	else
		if func_verificar_disponibilidade(NEW.id_exemplar) is false then
			raise exception 'O livro não está disponível para empréstimo.';
		else
			NEW.id_emprestimo = nextval('sq_emprestimo');
			NEW.dt_emprestimo := current_date;
			NEW.dt_devolucao := null;
			NEW.vl_multa := null;
			NEW.dt_pagamento := null;

			return NEW;
		end if;
	end if;
end;
$$

create trigger tg_bins_emprestimo
before insert on tb_emprestimo
for each row
execute function fn_insert_emprestimo();

/* Regras de empréstimo */

create or replace function fn_update_emprestimo()
returns trigger
language plpgsql
as
$$	
declare
	diferenca_emprestimo_devolucao 	integer;
	prazo_devolucao 				integer;
	prazo_pagamento 				integer;
	adicional 						numeric;
begin
	if NEW.id_emprestimo != OLD.id_emprestimo then
		raise exception 'O id do empréstimo não pode ser alterado.';
	elsif NEW.id_exemplar != OLD.id_exemplar then
		raise exception 'O exemplar não pode ser alterado.';
	elsif NEW.id_usuario != OLD.id_usuario then
		raise exception 'O usuário não pode ser alterado.';
	elsif NEW.dt_emprestimo != OLD.dt_emprestimo then
		raise exception 'A data do empréstimo não pode ser alterada.';
	elsif OLD.dt_devolucao != NEW.dt_devolucao then
		raise exception 'Um empréstimo já devolvido não pode ter a data de devolução alterada.';	
	elsif OLD.dt_pagamento != NEW.dt_pagamento then
		raise exception 'Um empréstimo já pago não pode ter a data de pagamento alterada.';
	elsif OLD.vl_multa is not null then
		raise exception 'A multa não pode ser alterada manualmente.';
	else
		/* verificar se há atraso */
		
		diferenca_emprestimo_devolucao := (NEW.dt_devolucao - NEW.dt_emprestimo);
		
		select nu_dias_locacao into prazo_devolucao from tb_parametro;
		
		if diferenca_emprestimo_devolucao > prazo_devolucao then
			select nu_prazo_pagamento into prazo_pagamento from tb_parametro;
			
			if (NEW.dt_pagamento - NEW.dt_devolucao) <= prazo_pagamento then
				/* Há atraso e o pagamento será feito na data da devolução ou dentro do prazo */
				NEW.vl_multa := func_calcular_multa(diferenca_emprestimo_devolucao - prazo_devolucao);
				return NEW;
			else
				if (NEW.dt_pagamento - NEW.dt_devolucao) > prazo_pagamento then
					/* Usuário pagou após o prazo limite de pagamento*/
					select nu_multiplicador_adicional into adicional from tb_parametro;
					
					NEW.vl_multa := (func_calcular_multa(diferenca_emprestimo_devolucao - prazo_devolucao)) * adicional;
					return NEW;
				else
					/* Usuário devolveu e não pagou */
					NEW.vl_multa := null;
					NEW.dt_pagamento := null;
					return NEW;
				end if;
			end if;
		else
			/* Não há atraso */
			NEW.vl_multa := 0;
			NEW.dt_pagamento := NEW.dt_devolucao;
			return NEW;
		end if;
	end if;
	
	return NEW;
end;
$$

create trigger tg_bup_tb_emprestimo
before update on tb_emprestimo
for each row
execute function fn_update_emprestimo();

create or replace function fn_after_update_emprestimo()
returns trigger
language plpgsql
as
$$
begin
	call PROC_ATUALIZAR_STATUS_USUARIO(OLD.id_usuario);
	
	return null;
end;
$$

create trigger tg_afup_emprestimo
after update on tb_emprestimo
for each row
execute function fn_after_update_emprestimo();

/* impedir deleção de um empréstimo */

create or replace function fn_del_emprestimo()
returns trigger
language plpgsql
as
$$
begin
	raise exception 'Um empréstimo não pode ser apagado do histórico.';
end;
$$

create trigger tg_bdel_emprestimo
before delete on tb_emprestimo 
for each row
execute function fn_del_emprestimo();

-- Relatório

create or replace procedure PROC_GERAR_RELATORIO(p_tipo_relatorio integer)
language plpgsql
as
$$
declare 
	prazo_devolucao integer;
begin
	case p_tipo_relatorio
		when 1 then
			-- Usuários com empréstimos em atraso
			
			drop table if exists temp_tb_atrasos;
			
			select nu_dias_locacao into prazo_devolucao from tb_parametro;
			
			create temporary table temp_tb_atrasos as
			select B.nm_usuario as nome, A.id_emprestimo as emprestimo 
			from tb_emprestimo A, tb_usuario B
			where A.id_usuario = B.id_usuario
			and dt_devolucao is null
			and current_date - dt_emprestimo > prazo_devolucao;
			
			raise notice 'Resultado do relatório registrado em "temp_tb_atrasos"';
		when 2 then 
			-- Livros mais emprestados no mês. 
			drop table if exists temp_tb_emprestimos;
			
			create temporary table temp_tb_emprestimos as
			select B.nm_livro, count(A.id_exemplar) as qtde_emprestimos 
			from tb_emprestimo A, tb_livro B, tb_exemplar C
			where C.id_exemplar = A.id_exemplar
			and B.id_livro = C.id_livro
			and extract(month from A.dt_emprestimo) = extract(month from current_date)
			group by B.nm_livro 
			order by qtde_emprestimos desc;
			
			raise notice 'Resultado do relatório registrado em "temp_tb_emprestimos"';
		when 3 then
			-- Total de multas não pagas.
			
			drop table if exists temp_tb_multas_abertas;
			
			select nu_dias_locacao into prazo_devolucao from tb_parametro;
			
			create temporary table temp_tb_multas_abertas as
			select count(id_emprestimo) as qtde_multas_nao_pagas from tb_emprestimo
			where vl_multa is null
			and current_date - dt_devolucao > prazo_devolucao;
			
			raise notice 'Resultado do relatório registrado em "temp_tb_multas_abertas"';
		else
			raise exception 'Tipo de relatório não existente.';
	end case;
end;
$$

call PROC_GERAR_RELATORIO(1);
select * from temp_tb_atrasos;

call PROC_GERAR_RELATORIO(2);
select * from temp_tb_emprestimos;

call PROC_GERAR_RELATORIO(3);
select * from temp_tb_multas_abertas;

/* TESTES */

-- CASO 1 – Empréstimo com sucesso
insert into tb_livro values (default, 'dom casmurro', 'machado de assis');
insert into tb_exemplar values (default, 1, current_date, true);
insert into tb_exemplar values (default, 1, current_date, true);
insert into tb_usuario values (default, '12345678901', 'joão silva', true);

call proc_realizar_emprestimo(1, 1);

-- CASO 2 – Empréstimo com usuário bloqueado
update tb_usuario
set fl_ativo = false
where id_usuario = 1;

call proc_realizar_emprestimo(1, 1);

-- CASO 3 – Empréstimo com apenas 1 exemplar
insert into tb_livro values (default, 'ensaio sobre a cegueira', 'josé saramago');
insert into tb_exemplar values (default, 2, current_date, true);

update tb_usuario
set fl_ativo = true
where id_usuario = 1;

select * from tb_emprestimo order by id_emprestimo desc;

call proc_realizar_emprestimo(3, 1);

-- CASO 4 – Devolução no prazo
call proc_realizar_emprestimo(1, 1);
call proc_registrar_devolucao(2);

select * from tb_emprestimo where id_emprestimo = 2;

-- OS SEGUINTES CASOS FORAM TESTADOS DURANTE O DESENVOLVIMENTO E 
-- NÃO PODEM SER TESTADOS COM O SISTEMA PRONTO POIS TANTO EMPRÉSTIMO 
-- QUANTO DEVOLUÇÃO E PAGAMENTO SÃO DEFINIDOS COM CURRENT_DATE.
-- PARA REALIZAR O TESTE É NECESSÁRIO ALTERAR A PROCEDURE DE REGISTRAR 
-- DEVOLUÇÃO E PAGAMENTO.
-- OBS: POR QUESTÃO DE INTEGRIDADE DO SISTEMA, VOU MANTER COM O CURRENT_DATE,
-- POIS DESSA MANEIRA O USUÁRIO NÃO PODE BURLAR O SISTEMA.

-- CASO 5 – Devolução com atraso e pagamento no prazo
-- CASO 6 – Pagamento fora do prazo (com adicional)
-- CASO 7 – Devolução com atraso e sem pagamento (usuário será bloqueado)
-- CASO 8 – Regulariza pendência e reativa usuário


-- CASO 9 – Tentativa de deletar usuário com empréstimos
delete from tb_usuario where id_usuario = 1;

-- CASO 10 – Tentativa de alterar a multa manualmente
update tb_emprestimo
set vl_multa = 99.99
where id_emprestimo = 2;

--Copyright (C)2014-2026 Gowin Semiconductor Corporation.
--All rights reserved.
--File Title: Template file for instantiation
--Tool Version: V1.9.12.02 (64-bit)
--IP Version: 1.1
--Part Number: GW5AST-LV138PG484AC1/I0
--Device: GW5AST-138
--Device Version: C
--Created Time: Mon Jun  1 22:16:34 2026

--Change the instance name and port connections to the signal names
----------Copy here to design--------

component Gowin_MULTALU
    port (
        dout: out std_logic_vector(29 downto 0);
        a: in std_logic_vector(9 downto 0);
        b: in std_logic_vector(17 downto 0);
        c: in std_logic_vector(9 downto 0);
        d: in std_logic_vector(9 downto 0)
    );
end component;

your_instance_name: Gowin_MULTALU
    port map (
        dout => dout,
        a => a,
        b => b,
        c => c,
        d => d
    );

----------Copy end-------------------

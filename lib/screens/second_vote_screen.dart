import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;


class SecondVoteScreen extends StatefulWidget {
  final String electionId;
  final String bundesland;

  const SecondVoteScreen({
    super.key,
    required this.electionId,
    required this.bundesland,
  });

  @override
  State<SecondVoteScreen> createState() =>
      _SecondVoteScreenState();
}


class _SecondVoteScreenState
    extends State<SecondVoteScreen> {

  bool isLoading = true;

  String? errorMessage;

  List<Map<String, dynamic>>
      partyLists = [];

  String? selectedPartyId;


  @override
  void initState() {
    super.initState();

    loadPartyLists();
  }


  Future<void> loadPartyLists() async {

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {

      final url = Uri.parse(
        'http://127.0.0.1:5000'
        '/elections/${widget.electionId}'
        '/party-lists',
      ).replace(
        queryParameters: {
          'bundesland':
              widget.bundesland,
        },
      );


      final response =
          await http.get(
        url,
      );


      final data =
          jsonDecode(
        response.body,
      );


      if (response.statusCode != 200 ||
          data['success'] != true) {

        throw Exception(
          data['message']?.toString() ??
              'Die Landeslisten '
              'konnten nicht geladen werden.',
        );
      }


      final raw =
          data['partyLists'];


      if (raw is! List) {
        throw Exception(
          'Der Server hat ungültige '
          'Wahldaten geliefert.',
        );
      }


      final loaded =
          raw
              .map<Map<String, dynamic>>(
        (item) =>
            Map<String, dynamic>.from(
          item,
        ),
      )
              .toList();


      if (!mounted) {
        return;
      }


      setState(() {
        partyLists = loaded;
        isLoading = false;
      });

    } catch (error) {

      if (!mounted) {
        return;
      }


      setState(() {
        errorMessage =
            error
                .toString()
                .replaceFirst(
          'Exception: ',
          '',
        );

        isLoading = false;
      });
    }
  }


  Map<String, dynamic>?
      get selectedParty {

    if (selectedPartyId == null) {
      return null;
    }


    for (final party
        in partyLists) {

      if (
          party['id'].toString() ==
              selectedPartyId
      ) {
        return party;
      }
    }


    return null;
  }


  void continueWithSelection() {

    final party =
        selectedParty;


    if (party == null) {
      return;
    }


    Navigator.pop(
      context,
      {
        'partyId':
            party['id'].toString(),

        'shortName':
            party['shortName'],

        'name':
            party['name'],

        'position':
            party['position'],
      },
    );
  }


  Widget buildLoading() {

    return const Center(
      child:
          CircularProgressIndicator(),
    );
  }


  Widget buildError() {

    return Center(
      child: Padding(
        padding:
            const EdgeInsets.all(
          24,
        ),
        child: Column(
          mainAxisSize:
              MainAxisSize.min,
          children: [

            const Icon(
              Icons.error_outline,
              size: 52,
              color: Colors.red,
            ),

            const SizedBox(
              height: 16,
            ),

            Text(
              errorMessage ??
                  'Ein Fehler ist aufgetreten.',
              textAlign:
                  TextAlign.center,
            ),

            const SizedBox(
              height: 20,
            ),

            ElevatedButton.icon(
              onPressed:
                  loadPartyLists,
              icon:
                  const Icon(
                Icons.refresh,
              ),
              label:
                  const Text(
                'Erneut versuchen',
              ),
            ),
          ],
        ),
      ),
    );
  }


  Widget buildPartyCard(
    Map<String, dynamic> party,
  ) {

    final partyId =
        party['id'].toString();

    final shortName =
        party['shortName']
                ?.toString() ??
            '';

    final fullName =
        party['name']
                ?.toString() ??
            '';

    final position =
        party['position']
                ?.toString() ??
            '';

    final selected =
        selectedPartyId ==
            partyId;


    return Material(
      color:
          selected
              ? const Color(
                  0xFFEAF2FF,
                )
              : Colors.white,
      elevation:
          selected ? 4 : 2,
      borderRadius:
          BorderRadius.circular(
        18,
      ),
      child: InkWell(
        borderRadius:
            BorderRadius.circular(
          18,
        ),
        onTap: () {
          setState(() {
            selectedPartyId =
                partyId;
          });
        },
        child: Container(
          padding:
              const EdgeInsets.all(
            16,
          ),
          decoration:
              BoxDecoration(
            borderRadius:
                BorderRadius.circular(
              18,
            ),
            border:
                Border.all(
              color:
                  selected
                      ? const Color(
                          0xFF0D47A1,
                        )
                      : const Color(
                          0xFFE0E4EA,
                        ),
              width:
                  selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [

              Container(
                width: 48,
                height: 48,
                alignment:
                    Alignment.center,
                decoration:
                    BoxDecoration(
                  color:
                      selected
                          ? const Color(
                              0xFF0D47A1,
                            )
                          : const Color(
                              0xFFEAF2FF,
                            ),
                  shape:
                      BoxShape.circle,
                ),
                child: Text(
                  position,
                  style:
                      TextStyle(
                    color:
                        selected
                            ? Colors.white
                            : const Color(
                                0xFF0D47A1,
                              ),
                    fontSize: 16,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
              ),

              const SizedBox(
                width: 16,
              ),

              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment
                          .start,
                  children: [

                    Text(
                      shortName,
                      style:
                          const TextStyle(
                        fontSize: 17,
                        fontWeight:
                            FontWeight.bold,
                      ),
                    ),

                    const SizedBox(
                      height: 5,
                    ),

                    Text(
                      fullName,
                      style:
                          const TextStyle(
                        fontSize: 14,
                        color:
                            Colors.black54,
                        height: 1.3,
                      ),
                    ),

                    const SizedBox(
                      height: 4,
                    ),

                    Text(
                      'Listenplatz $position',
                      style:
                          const TextStyle(
                        fontSize: 12,
                        color:
                            Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(
                width: 10,
              ),

              Radio<String>(
                value:
                    partyId,
                groupValue:
                    selectedPartyId,
                activeColor:
                    const Color(
                  0xFF0D47A1,
                ),
                onChanged:
                    (value) {
                  setState(() {
                    selectedPartyId =
                        value;
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }


  Widget buildMainContent() {

    return Center(
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(
          maxWidth: 760,
        ),
        child: Column(
          children: [

            Padding(
              padding:
                  const EdgeInsets
                      .fromLTRB(
                20,
                20,
                20,
                14,
              ),
              child: Card(
                elevation: 4,
                shape:
                    RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius
                          .circular(
                    24,
                  ),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets
                          .all(
                    24,
                  ),
                  child: Column(
                    children: [

                      const CircleAvatar(
                        radius: 35,
                        backgroundColor:
                            Color(
                          0xFF0D47A1,
                        ),
                        child: Icon(
                          Icons.groups,
                          color:
                              Colors.white,
                          size: 34,
                        ),
                      ),

                      const SizedBox(
                        height: 16,
                      ),

                      const Text(
                        'Zweitstimme',
                        style:
                            TextStyle(
                          fontSize: 28,
                          fontWeight:
                              FontWeight
                                  .bold,
                        ),
                      ),

                      const SizedBox(
                        height: 8,
                      ),

                      const Text(
                        'Wählen Sie eine '
                        'Landesliste für Ihr '
                        'Bundesland.',
                        textAlign:
                            TextAlign.center,
                        style:
                            TextStyle(
                          fontSize: 16,
                          color:
                              Colors.black54,
                        ),
                      ),

                      const SizedBox(
                        height: 16,
                      ),

                      Container(
                        padding:
                            const EdgeInsets
                                .symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        decoration:
                            BoxDecoration(
                          color:
                              const Color(
                            0xFFEAF2FF,
                          ),
                          borderRadius:
                              BorderRadius
                                  .circular(
                            20,
                          ),
                        ),
                        child: Text(
                          widget.bundesland,
                          style:
                              const TextStyle(
                            color:
                                Color(
                              0xFF0D47A1,
                            ),
                            fontWeight:
                                FontWeight.bold,
                          ),
                        ),
                      ),

                      const SizedBox(
                        height: 10,
                      ),

                      Text(
                        '${partyLists.length} '
                        'Landeslisten',
                        style:
                            const TextStyle(
                          color:
                              Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            Padding(
              padding:
                  const EdgeInsets
                      .symmetric(
                horizontal: 20,
              ),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment
                        .stretch,
                children: [

                  const Text(
                    'Landeslisten',
                    style:
                        TextStyle(
                      fontSize: 21,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),

                  const SizedBox(
                    height: 5,
                  ),

                  const Text(
                    'Die Reihenfolge entspricht '
                    'der amtlichen Reihenfolge '
                    'für dieses Bundesland.',
                    style:
                        TextStyle(
                      color:
                          Colors.black54,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(
              height: 14,
            ),

            Expanded(
              child: ListView.separated(
                padding:
                    const EdgeInsets
                        .fromLTRB(
                  20,
                  0,
                  20,
                  20,
                ),
                itemCount:
                    partyLists.length,
                separatorBuilder:
                    (
                  context,
                  index,
                ) =>
                        const SizedBox(
                  height: 12,
                ),
                itemBuilder:
                    (
                  context,
                  index,
                ) {

                  return buildPartyCard(
                    partyLists[index],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }


  @override
  Widget build(
    BuildContext context,
  ) {

    return Scaffold(
      backgroundColor:
          const Color(
        0xFFF4F6FA,
      ),

      appBar: AppBar(
        backgroundColor:
            const Color(
          0xFF0D47A1,
        ),
        foregroundColor:
            Colors.white,
        title:
            const Text(
          'Zweitstimme',
        ),
      ),

      body:
          isLoading
              ? buildLoading()
              : errorMessage != null
                  ? buildError()
                  : buildMainContent(),

      bottomNavigationBar:
          isLoading ||
                  errorMessage != null
              ? null
              : SafeArea(
                  child: Container(
                    decoration:
                        const BoxDecoration(
                      color:
                          Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color:
                              Color(
                            0x22000000,
                          ),
                          blurRadius: 8,
                          offset:
                              Offset(
                            0,
                            -2,
                          ),
                        ),
                      ],
                    ),
                    padding:
                        const EdgeInsets
                            .all(
                      14,
                    ),
                    child: Center(
                      heightFactor: 1,
                      child:
                          ConstrainedBox(
                        constraints:
                            const BoxConstraints(
                          maxWidth: 720,
                        ),
                        child:
                            SizedBox(
                          width:
                              double.infinity,
                          height: 52,
                          child:
                              ElevatedButton.icon(
                            onPressed:
                                selectedPartyId ==
                                        null
                                    ? null
                                    : continueWithSelection,
                            icon:
                                const Icon(
                              Icons
                                  .arrow_forward,
                            ),
                            label:
                                const Text(
                              'Weiter zur Zusammenfassung',
                              style:
                                  TextStyle(
                                fontSize: 16,
                              ),
                            ),
                            style:
                                ElevatedButton
                                    .styleFrom(
                              backgroundColor:
                                  const Color(
                                0xFF0D47A1,
                              ),
                              foregroundColor:
                                  Colors.white,
                              shape:
                                  RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius
                                        .circular(
                                  14,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
    );
  }
}
